import time, urllib.request, email.utils, statistics, socket, struct
offsets=[]
for i in range(9):
    t0=time.time()
    try:
        req=urllib.request.Request('https://api.github.com/zen', headers={'User-Agent':'ant-clock-check','Cache-Control':'no-cache'})
        with urllib.request.urlopen(req, timeout=20) as r:
            date_hdr=r.headers.get('Date')
        t1=time.time()
        server=email.utils.parsedate_to_datetime(date_hdr).timestamp()
        mid=(t0+t1)/2
        off=server-mid
        offsets.append(off)
        print(f"sample {i+1} server_date={date_hdr} rtt={t1-t0:.3f} offset_seconds={off:.3f}")
    except Exception as e:
        print(f"sample {i+1} error {e}")
    time.sleep(1)
if offsets:
    print(f"median_offset_seconds={statistics.median(offsets):.3f}")
    print(f"min_offset_seconds={min(offsets):.3f} max_offset_seconds={max(offsets):.3f}")
print("local_utc", time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime()))
# NTP attempt
try:
    data=b'\x1b'+47*b'\0'
    s=socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(5)
    s.sendto(data, ('pool.ntp.org',123))
    msg,_=s.recvfrom(1024)
    secs=struct.unpack('!I', msg[40:44])[0]-2208988800
    print("ntp_server_time", secs, "offset", secs-time.time())
except Exception as e:
    print("ntp_error", repr(e))
