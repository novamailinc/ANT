#!/usr/bin/env python3
import sys, os, json, hashlib, base64, urllib.request
sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/bin")
from dynamic_credentials import add_surrogate_to_request, read_json_response
ALLOWED=["api.github.com"]; CRED="custom.github"
REPO="/repos/novamailinc/ANT"
def api(method, path, body=None):
    url=f"https://api.github.com{path}"
    data=json.dumps(body).encode() if body is not None else None
    req=urllib.request.Request(url, data=data, method=method, headers={"User-Agent":"NovaWorks/1.0","Accept":"application/vnd.github+json","Content-Type":"application/json"})
    add_surrogate_to_request(req, CRED, allowed_hosts=ALLOWED)
    with urllib.request.urlopen(req, timeout=60) as resp:
        return read_json_response(resp)
def blob_sha(data):
    return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
root=os.path.expanduser("~/workspace/ant")
exclude_dirs={".git"}
exclude_files={"itest/ant-itest","itest/btcd-itest"}
def excluded(rel):
    if rel in exclude_files:
        return True
    if rel.startswith("bitcoin_core/"):
        return True
    if "__pycache__" in rel:
        return True
    if rel.startswith("itest/output"):
        return True
    if rel.lower().endswith((".png",".ico",".bmp",".ttf",".db",".pyc")):
        return True
    return False
local={}
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:]=[d for d in dirnames if d not in exclude_dirs]
    for fn in filenames:
        full=os.path.join(dirpath,fn)
        rel=os.path.relpath(full,root)
        if excluded(rel):
            continue
        with open(full,'rb') as fh:
            data=fh.read()
        local[rel]=(blob_sha(data), data, os.access(full, os.X_OK))
ref=api("GET", f"{REPO}/git/ref/heads/main")
head=ref["object"]["sha"]
print("remote head", head)
commit=api("GET", f"{REPO}/git/commits/{head}")
tree_sha=commit["tree"]["sha"]
tree=api("GET", f"{REPO}/git/trees/{tree_sha}?recursive=1")
remote={e["path"]:e["sha"] for e in tree["tree"] if e["type"]=="blob"}
print("remote files", len(remote), "local files", len(local), "truncated", tree.get("truncated"))
changed=[p for p in sorted(local) if remote.get(p)!=local[p][0]]
deleted=[p for p in sorted(remote) if p not in local and not excluded(p)]
print("changed or new", len(changed))
for p in changed:
    print("CHANGED", p)
print("deleted", len(deleted))
for p in deleted:
    print("DELETED", p)
if "--push" not in sys.argv:
    sys.exit(0)
tree_entries=[]
for p in changed:
    sha, data, executable = local[p]
    blob=api("POST", f"{REPO}/git/blobs", {"content": base64.b64encode(data).decode(), "encoding":"base64"})
    print("uploaded", p, blob["sha"])
    tree_entries.append({"path":p,"mode":"100755" if executable else "100644","type":"blob","sha":blob["sha"]})
for p in deleted:
    tree_entries.append({"path":p,"mode":"100644","type":"blob","sha":None})
new_tree=api("POST", f"{REPO}/git/trees", {"base_tree":tree_sha,"tree":tree_entries})
print("new tree", new_tree["sha"])
msg="ANT four task pass: skipped cases, bitcoind suite, upstream control, clock check, ant invoice prefix"
new_commit=api("POST", f"{REPO}/git/commits", {"message":msg,"tree":new_tree["sha"],"parents":[head]})
print("new commit", new_commit["sha"])
updated=api("PATCH", f"{REPO}/git/refs/heads/main", {"sha":new_commit["sha"],"force":False})
print("ref updated", updated["object"]["sha"])
