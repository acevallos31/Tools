#!/usr/bin/env python3
"""Isolated, non-recursive DNS fixture. Never bind to a production interface."""
import argparse
import ipaddress
import socketserver
import struct
import threading

ZONE="m365-lab.test"
TTL=20

def encode(name):
    return b"".join(bytes([len(part)])+part.encode("ascii") for part in name.split("."))+b"\0"

def reply(packet):
    if len(packet)<12:
        return None
    ident,flags,qd,_,_,_=struct.unpack("!6H",packet[:12])
    if qd!=1 or flags & 0xF800:
        return None
    pos=12
    labels=[]
    try:
        while packet[pos]:
            size=packet[pos]
            if size>63 or pos+1+size>len(packet):
                return None
            labels.append(packet[pos+1:pos+1+size].decode("ascii").lower())
            pos+=size+1
        pos+=1
        qtype,qclass=struct.unpack("!HH",packet[pos:pos+4])
    except (IndexError,UnicodeError,struct.error):
        return None
    name=".".join(labels)
    question=packet[12:pos+4]
    answers=[]
    rcode=0
    def rr(owner,typ,data,ttl=TTL):
        return encode(owner)+struct.pack("!HHIH",typ,1,ttl,len(data))+data
    known=name in ("exact."+ZONE,"alias."+ZONE,"target."+ZONE,"child.suffix."+ZONE)
    if not known:
        rcode=3
    elif qclass==1 and qtype==1:
        owner=name
        if name=="alias."+ZONE:
            owner="target."+ZONE
            answers.append(rr(name,5,encode(owner),12))
        for address in ("192.0.2.10","192.0.2.11"):
            answers.append(rr(owner,1,ipaddress.IPv4Address(address).packed))
    return struct.pack("!6H",ident,0x8480|(flags&0x0100)|rcode,1,len(answers),0,0)+question+b"".join(answers)

class UDP(socketserver.BaseRequestHandler):
    def handle(self):
        if self.client_address[0]!=self.server.allowed:
            return
        data,sock=self.request
        result=reply(data)
        if result:
            sock.sendto(result,self.client_address)

class TCP(socketserver.BaseRequestHandler):
    def handle(self):
        if self.client_address[0]!=self.server.allowed:
            return
        self.request.settimeout(3)
        with self.request.makefile("rb") as stream:
            size=stream.read(2)
            if len(size)!=2:
                return
            data=stream.read(struct.unpack("!H",size)[0])
            result=reply(data)
            if result:
                self.request.sendall(struct.pack("!H",len(result))+result)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--bind",required=True)
    p.add_argument("--allow",required=True)
    a=p.parse_args()
    bind=ipaddress.IPv4Address(a.bind)
    allow=ipaddress.IPv4Address(a.allow)
    if not bind.is_private or bind.is_unspecified or bind.is_loopback or not allow.is_private or allow==bind:
        p.error("Use distinct private lab addresses")
    with socketserver.ThreadingUDPServer((str(bind),53),UDP) as udp, socketserver.ThreadingTCPServer((str(bind),53),TCP) as tcp:
        for server in (udp,tcp):
            server.allowed=str(allow)
            server.daemon_threads=True
        threading.Thread(target=tcp.serve_forever,daemon=True).start()
        print(f"Fixture listening on {bind}:53 UDP/TCP; only {allow}",flush=True)
        udp.serve_forever()

if __name__=="__main__":
    main()
