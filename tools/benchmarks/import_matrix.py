"""Reproduce the local text-reader comparison. Fresh output directory; no user data."""
import argparse, csv, datetime, gzip, hashlib, json, os, pathlib, random, shutil
import socket, subprocess, sys, tempfile, threading, time

parser = argparse.ArgumentParser()
parser.add_argument("out", type=pathlib.Path)
parser.add_argument("--sizes", nargs="+", type=int, default=[10,100,500,1000,5000,10000])
parser.add_argument("--threads", type=int, default=6)
parser.add_argument("--limit-gib", type=float, default=22)
parser.add_argument("--repeat", type=int, default=1)
parser.add_argument("--check-all", action="store_true")
args = parser.parse_args()
root = args.out.resolve()
root.mkdir(parents=True, exist_ok=False)
worker = pathlib.Path(__file__).with_name("import_case.R").resolve()
tasks = ["full","five","filter","group","export","gzip"]
engines = ["readr","vroom","fread","polars","scan"]
env = dict(os.environ, POLARS_MAX_THREADS=str(args.threads), VROOM_THREADS=str(args.threads),
           OMP_NUM_THREADS=str(args.threads), OPENBLAS_NUM_THREADS="1", VECLIB_MAXIMUM_THREADS="1")
lock = threading.Lock()
def event(state, **details):
    stamp = datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
    with lock, (root/"events.jsonl").open("a") as log:
        print(json.dumps(dict(time=stamp,state=state,**details)), file=log, flush=True)

def fixture():
    # Constant width makes exact reference counts and comparable projections possible.
    block = bytearray()
    for i in range(1,25001):
        vals = [f"{i:018}", i%10, i, 100+i%97, i%100, i%41, i%31, i%19 if i%25 else ""]
        line = ("\t".join(map(str, vals))+f"\ttype={i%7}|").encode()
        text = hashlib.shake_128(str(i).encode()).hexdigest(200).encode()
        block.extend(line + text[:399-len(line)] + b"\n")
    assert len(block)==10000000
    return block

def supervise(proc, done, name):
    # Resource guard on this child only. Public status is driven by child exit events.
    while not done.wait(2):
        stat = subprocess.run(["ps","-o","rss=","-p",str(proc.pid)], capture_output=True,text=True)
        if not stat.stdout.strip().isdigit(): continue
        rss = int(stat.stdout.strip())*1024
        if rss > args.limit_gib*2**30:
            event("rss_limit",case=name,rss=rss)
            proc.terminate()
            return

def bench(engine, task, mb, rep, path):
    name = f"{mb}_{rep}_{engine}_{task}"
    log = root/(name+".log")
    begin = time.monotonic()
    with log.open("w") as f:
        p = subprocess.Popen(["Rscript","--vanilla",str(worker),str(path),str(mb),engine,task],
                             env=env,stdout=f,stderr=subprocess.STDOUT)
        event("started",case=name,pid=p.pid)
        done = threading.Event()
        t = threading.Thread(target=supervise,args=(p,done,name),daemon=True)
        t.start()
        _, code, stats = os.wait4(p.pid,0)
        p.returncode = os.waitstatus_to_exitcode(code)
        done.set()
        t.join()
    seconds = time.monotonic()-begin
    peak = stats.ru_maxrss if sys.platform=="darwin" else stats.ru_maxrss*1024
    rows = [r.split("\t") for r in log.read_text().splitlines() if r.startswith("RESULT\t")]
    ok = p.returncode==0 and len(rows)==1
    seconds_r, n = rows[0][1:] if ok else ("","")
    event("pass" if ok else "failed",case=name,code=p.returncode,peak_bytes=peak)
    return (mb,rep,engine,task,path.stat().st_size,seconds_r,n,peak,round(seconds,4),"PASS" if ok else "FAIL")

def main():
    if any(mb<=0 or mb%10 for mb in args.sizes): raise ValueError("use multiples of 10 MB")
    if shutil.disk_usage(root).free < (max(args.sizes)*4+10000)*1e6: raise RuntimeError("limited space")
    event("submission",run_id=root.name,host=socket.gethostname(),pid=os.getpid(),monitor="parent/wait4",
          cmd=sys.argv,worker_sha256=hashlib.sha256(worker.read_bytes()).hexdigest(),attempt=1,
          mode="REPAIR_PREAUTHORIZED",limit_gib=args.limit_gib,threads=args.threads,
          expected=len(args.sizes)*len(tasks)*len(engines)*args.repeat)
    print("monitor",os.getpid(),root,flush=True)
    header = b"Sample_ID\tbatch\tpos\tdepth\talt\tqual\trep1\trep2\tannotation\n"
    block = fixture()
    rng = random.Random(62)
    failures = []
    with (root/"metrics.csv").open("x") as f:
        writer=csv.writer(f)
        writer.writerow("mb,rep,engine,task,input_bytes,elapsed_s,rows,peak_bytes,process_s,status".split(","))
        for mb in args.sizes:
            with tempfile.TemporaryDirectory(prefix="generated_",dir=root) as tmp:
                folder=pathlib.Path(tmp)
                plain=folder/"table.tsv"
                zipped=folder/"table.tsv.gz"
                # Put all transient R files on the same volume as the generated data.
                env["TMPDIR"]=tmp
                with plain.open("xb") as out, gzip.open(zipped,"xb",compresslevel=1) as gz:
                    for out_file in (out,gz): out_file.write(header)
                    for _ in range(mb//10):
                        out.write(block)
                        gz.write(block)
                event("fixture",mb=mb,plain=plain.stat().st_size,gzip=zipped.stat().st_size)
                for rep in range(1,args.repeat+1):
                    cases=[(e,t) for t in tasks for e in engines]
                    rng.shuffle(cases)
                    for e,t in cases:
                        row=bench(e,t,mb,rep,zipped if t=="gzip" else plain)
                        writer.writerow(row)
                        f.flush()
                        if row[-1]!="PASS":
                            failures.append((mb,e,t))
                            print("FAIL",mb,e,t,flush=True)
                            if not args.check_all: raise RuntimeError(failures)
                    print("completed",mb,rep,flush=True)
    if failures: raise RuntimeError(failures)
    event("complete")
if __name__=="__main__":
    try: main()
    except BaseException as exc:
        event("stopped",error=str(exc))
        raise
