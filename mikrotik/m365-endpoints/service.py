"""Read external lab configuration and run the continuous worker."""
import json
import os
import sys
import time
from pathlib import Path

HEALTH=Path("/tmp/m365-health.json")

def arguments(cfg):
    allowed={"version","areas","scope","hosts","resolvers","interval","apply","router","identity","user"}
    if not isinstance(cfg,dict) or set(cfg)-allowed:
        raise ValueError("Unknown configuration fields")
    hosts=cfg["hosts"]
    resolvers=cfg.get("resolvers",[])
    areas=cfg.get("areas",["Exchange"])
    for values in (hosts,resolvers,areas):
        if not isinstance(values,list) or any(not isinstance(x,str) or not x or x.startswith("-") for x in values):
            raise ValueError("Invalid configuration array")
    if not hosts or not areas:
        raise ValueError("Hosts and areas required")
    apply=cfg.get("apply",False)
    if type(apply) is not bool:
        raise ValueError("apply must be boolean")
    args=["--state","/state","--health-file",str(HEALTH),"--version",str(cfg["version"]),
          "--scope",str(cfg.get("scope","CHR")),"--interval",str(cfg.get("interval",3)),"--areas",*areas]
    for host in hosts:
        args.extend(["--host",host])
    for resolver in resolvers:
        args.extend(["--resolver",resolver])
    if apply:
        args.extend(["--apply","--router",cfg["router"],"--identity",cfg["identity"],"--user",cfg.get("user","m365-lab"),
                     "--ca","/run/lab-ca.crt","--password-file","/run/lab-password"])
    return args

def healthy(path=HEALTH,now=None,max_age=60):
    try:
        row=json.loads(path.read_text())
        age=(time.time() if now is None else now)-row["timestamp"]
        return row["status"] in {"synced","preview"} and 0<=age<=max_age
    except (ValueError,KeyError,TypeError,OSError):
        return False

def main():
    if sys.argv[1:]==["health"]:
        return 0 if healthy() else 1
    if len(sys.argv)!=2:
        raise ValueError("Supply configuration JSON file")
    cfg=json.loads(Path(sys.argv[1]).read_text())
    args=arguments(cfg)
    HEALTH.unlink(missing_ok=True)
    os.execv(sys.executable,[sys.executable,"/app/worker.py",*args])

if __name__=="__main__":
    raise SystemExit(main())
