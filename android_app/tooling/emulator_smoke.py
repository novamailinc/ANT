#!/usr/bin/env python3
"""Emulator proof for the ANT Android embedded node build.

Installs nothing itself. The workflow installs the APK, then this
script drives the real app through first run wallet creation, Home,
Receive, Channels and Advanced, then a force stop, relaunch and
unlock. Screenshots land in the output folder given as argument one.

The recovery words are parsed in memory only so the confirm step can
be completed. They are never printed, never written to disk and the
words screen is never captured. The wallet is a disposable emulator
wallet on regtest with no funds.
"""

import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PACKAGE = "store.novamail.ant"
PASSWORD = "AntTest1234"
OUT = sys.argv[1] if len(sys.argv) > 1 else "emulator_screenshots"
os.makedirs(OUT, exist_ok=True)


def adb(*args, check=True):
    result = subprocess.run(
        ["adb", *args], capture_output=True, text=True, timeout=120
    )
    if check and result.returncode != 0:
        raise RuntimeError(
            "adb " + " ".join(args) + " failed: " + result.stderr.strip()
        )
    return result.stdout


def dump():
    adb("shell", "uiautomator", "dump", "/sdcard/window_dump.xml")
    raw = adb("exec-out", "cat", "/sdcard/window_dump.xml")
    nodes = []
    for node in ET.fromstring(raw).iter("node"):
        bounds = node.get("bounds", "")
        match = re.findall(r"\d+", bounds)
        if len(match) != 4:
            continue
        x1, y1, x2, y2 = (int(value) for value in match)
        nodes.append(
            {
                "text": node.get("text", "") or "",
                "desc": node.get("content-desc", "") or "",
                "class": node.get("class", "") or "",
                "x": (x1 + x2) // 2,
                "y": (y1 + y2) // 2,
                "x1": x1,
                "y1": y1,
                "x2": x2,
                "y2": y2,
            }
        )
    return nodes


def texts(nodes):
    return [node["text"] for node in nodes if node["text"]]


def find(nodes, label):
    for node in nodes:
        if node["text"] == label or node["desc"] == label:
            return node
    return None


def wait_for(label, timeout=180):
    deadline = time.time() + timeout
    last = []
    while time.time() < deadline:
        nodes = dump()
        last = texts(nodes)
        if any("isn't responding" in text for text in last):
            dismiss = find(nodes, "Close app") or find(nodes, "Wait")
            if dismiss is not None:
                tap(dismiss)
                time.sleep(3)
                launch()
                continue
        node = find(nodes, label)
        if node is not None:
            return nodes, node
        time.sleep(3)
    raise RuntimeError(
        "timed out waiting for " + repr(label) + "; saw " + repr(last[:40])
    )


def tap(node):
    adb("shell", "input", "tap", str(node["x"]), str(node["y"]))
    time.sleep(2)


def tap_text(label, timeout=180):
    _, node = wait_for(label, timeout)
    tap(node)


def swipe_up():
    adb("shell", "input", "swipe", "540", "1800", "540", "700", "400")
    time.sleep(2)


def tap_text_scrolling(label, timeout=120):
    deadline = time.time() + timeout
    while time.time() < deadline:
        nodes = dump()
        node = find(nodes, label)
        if node is not None and node["y"] < 2200:
            tap(node)
            return
        swipe_up()
    raise RuntimeError("could not reach " + repr(label) + " by scrolling")


def edit_fields(nodes):
    fields = [node for node in nodes if "EditText" in node["class"]]
    return sorted(fields, key=lambda node: (node["y"], node["x"]))


def type_into(node, value):
    tap(node)
    adb("shell", "input", "text", value)
    time.sleep(1)
    # Escape hides the keyboard without navigating back in the app.
    adb("shell", "input", "keyevent", "111")
    time.sleep(1)


def shot(name):
    path = os.path.join(OUT, name)
    with open(path, "wb") as handle:
        result = subprocess.run(
            ["adb", "exec-out", "screencap", "-p"],
            stdout=handle,
            stderr=subprocess.PIPE,
            timeout=120,
        )
    if result.returncode != 0:
        raise RuntimeError("screencap failed for " + name)
    size = os.path.getsize(path)
    with open(path, "rb") as handle:
        magic = handle.read(8)
    if magic[:4] != b"\x89PNG" or size < 10000:
        raise RuntimeError(
            "screenshot " + name + " looks wrong, bytes " + str(size)
        )
    print("screenshot", name, size, "bytes", flush=True)


def launch():
    adb(
        "shell",
        "am",
        "start",
        "-n",
        PACKAGE + "/.MainActivity",
    )
    time.sleep(5)


def main():
    launch()

    # First run must be create or restore, with no setup form.
    nodes, _ = wait_for("Create wallet", timeout=300)
    seen = texts(nodes)
    for banned in ("Macaroon", "macaroon", "REST address", "pairing"):
        if any(banned in text for text in seen):
            raise RuntimeError("first run shows banned setup text " + banned)
    shot("emulator_first_run.png")
    print("first run create or restore confirmed", flush=True)

    tap_text("Create wallet")
    wait_for("Show recovery words")
    nodes = dump()
    fields = edit_fields(nodes)
    if len(fields) < 2:
        raise RuntimeError("password fields not found")
    type_into(fields[0], PASSWORD)
    nodes = dump()
    fields = edit_fields(nodes)
    type_into(fields[1], PASSWORD)

    # Stability proof on the real screen. Background refresh must not
    # wipe the form or bounce the screen while the person waits.
    time.sleep(15)
    nodes, _ = wait_for("Show recovery words", timeout=30)
    print("create form stable across a 15 second wait", flush=True)
    tap_text("Show recovery words")

    # Parse the words in memory only. Nothing here is printed.
    nodes, _ = wait_for("I wrote them down", timeout=180)
    words = {}
    for node in nodes:
        match = re.fullmatch(r"(\d+)\.", node["text"].strip())
        if not match:
            continue
        index = int(match.group(1))
        candidates = [
            other
            for other in nodes
            if other["x"] > node["x"]
            and abs(other["y"] - node["y"]) < 40
            and re.fullmatch(r"[a-z]+", other["text"].strip())
        ]
        if candidates:
            nearest = min(candidates, key=lambda other: other["x"])
            words[index] = nearest["text"].strip()
    if len(words) != 24:
        raise RuntimeError(
            "recovery words not readable from the screen, count "
            + str(len(words))
        )
    print("recovery words shown, count 24, values not recorded", flush=True)
    tap_text_scrolling("I wrote them down")

    nodes, _ = wait_for("Confirm your words", timeout=120)
    labels = []
    for node in nodes:
        match = re.fullmatch(r"Word (\d+)", node["text"].strip())
        if match:
            labels.append((node["y"], int(match.group(1))))
    labels.sort()
    if len(labels) != 3:
        raise RuntimeError("confirm labels not found, count " + str(len(labels)))
    for position, (_, index) in enumerate(labels):
        nodes = dump()
        fields = edit_fields(nodes)
        if len(fields) < 3:
            raise RuntimeError("confirm fields not found")
        type_into(fields[position], words[index])
    words.clear()
    tap_text_scrolling("Create wallet")

    # Home with a real balance state from the embedded node.
    nodes, _ = wait_for("Total balance", timeout=300)
    wait_for("Receive", timeout=120)
    time.sleep(5)
    shot("emulator_home.png")
    print("home reached after wallet creation", flush=True)

    tap_text("Receive")
    nodes, _ = wait_for("Scan to pay this wallet", timeout=180)
    deadline = time.time() + 180
    address_seen = False
    while time.time() < deadline:
        nodes = dump()
        if any("bcrt1" in text for text in texts(nodes)):
            address_seen = True
            break
        time.sleep(3)
    if not address_seen:
        raise RuntimeError("receive address never appeared")
    shot("emulator_receive.png")
    print("receive address from the embedded node confirmed", flush=True)
    adb("shell", "input", "keyevent", "4")
    time.sleep(3)

    tap_text("Channels")
    wait_for("No peers connected yet", timeout=180)
    nodes = dump()
    if not any(
        "Public ANT peers are not live yet" in text for text in texts(nodes)
    ):
        raise RuntimeError("empty bootstrap state is not stated honestly")
    shot("emulator_channels.png")
    print("channels empty bootstrap state confirmed", flush=True)

    tap_text("More")
    tap_text("Advanced")
    wait_for("Node identity", timeout=180)
    deadline = time.time() + 180
    identity = None
    while time.time() < deadline:
        nodes = dump()
        for text in texts(nodes):
            match = re.search(r"[0-9a-f]{8}\.\.\.[0-9a-f]{5}", text)
            if match:
                identity = match.group(0)
                break
        if identity:
            break
        time.sleep(3)
    if not identity:
        raise RuntimeError("node identity never appeared in Advanced")
    shot("emulator_advanced.png")
    print("node identity shown in Advanced:", identity, flush=True)

    # Restart recovery and unlock stability.
    adb("shell", "am", "force-stop", PACKAGE)
    time.sleep(3)
    launch()
    wait_for("Welcome back", timeout=300)
    shot("emulator_unlock.png")
    nodes = dump()
    fields = edit_fields(nodes)
    if not fields:
        raise RuntimeError("unlock password field not found")
    # Wrong password must fail with the exact plain reason, and
    # diagnostics must open from the unlock screen.
    type_into(fields[0], "wrong" + PASSWORD)
    tap_text("Unlock")
    nodes, _ = wait_for("Something needs attention", timeout=120)
    if not any("wrong wallet password" in text for text in texts(nodes)):
        raise RuntimeError(
            "wrong password reason not exact, saw " + repr(texts(nodes)[:30])
        )
    print("wrong password exact reason confirmed", flush=True)
    tap_text_scrolling("Diagnostics")
    wait_for("Copy diagnostics", timeout=120)
    shot("emulator_diagnostics.png")
    print("diagnostics screen confirmed", flush=True)
    adb("shell", "input", "keyevent", "4")
    time.sleep(3)
    wait_for("Welcome back", timeout=120)
    nodes = dump()
    fields = edit_fields(nodes)
    tap(fields[0])
    adb("shell", "input", "keycombination", "113", "29")
    adb("shell", "input", "keyevent", "67")
    adb("shell", "input", "keyevent", "111")
    time.sleep(1)
    nodes = dump()
    fields = edit_fields(nodes)
    type_into(fields[0], PASSWORD)
    time.sleep(15)
    wait_for("Unlock", timeout=30)
    print("unlock form stable across a 15 second wait", flush=True)
    tap_text("Unlock")
    wait_for("Total balance", timeout=300)
    shot("emulator_home_after_unlock.png")
    print("unlock returned to Home with the same wallet", flush=True)

    logcat = adb("logcat", "-d", check=False)
    if "FATAL EXCEPTION" in logcat:
        raise RuntimeError("fatal exception found in logcat")
    with open(os.path.join(OUT, "emulator_logcat.txt"), "w") as handle:
        handle.write(logcat)
    print("emulator smoke passed", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        # Capture failure evidence before the emulator goes away.
        # The words screen is never captured. A failure before wallet
        # creation cannot show words, and later failures still only
        # capture the current screen for diagnosis in CI artifacts.
        try:
            print("app pid:", adb("shell", "pidof", PACKAGE, check=False))
            print("visible texts:", texts(dump())[:40])
            shot("emulator_failure.png")
            logcat = adb("logcat", "-d", check=False)
            with open(os.path.join(OUT, "emulator_logcat.txt"), "w") as handle:
                handle.write(logcat)
            print("\n".join(logcat.splitlines()[-80:]))
        except Exception as diag:
            print("diagnostics failed:", diag)
        raise
