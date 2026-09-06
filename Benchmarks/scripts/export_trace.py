from pathlib import Path
import argparse,subprocess
from analyze_trace import summarize
p=argparse.ArgumentParser();p.add_argument('directories',nargs='+',type=Path);args=p.parse_args()
for root in args.directories:
 for schema in ['metal-gpu-intervals','ca-client-presented-handler']:
  path=root/(schema+'.xml')
  if not path.exists():
   subprocess.run(['xcrun','xctrace','export','--input',str(root/'gpu.trace'),'--xpath',f'/trace-toc/run[@number="1"]/data/table[@schema="{schema}"]','--output',str(path)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True)
 print(root.name,summarize(root))
