#!/usr/bin/env python3
"""Send bounded UDP samples only to the existing isolated CHR lab."""
import socket
import time

with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as sock:
    sock.bind(("192.168.250.2",49198))
    start=time.monotonic()
    count=0
    while time.monotonic()-start<25:
        sock.sendto(b"M365-LAB-TTL",("192.168.250.1",49199))
        count+=1
        time.sleep(0.05)
    print(f"Sent {count} lab datagrams; no response expected.")
