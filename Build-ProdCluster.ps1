# Builds the Pulaski prod NKP cluster sup-k8s-pkc01 from the jump host.
# Self-managed and air-gapped, same NKP 2.19.0 shape as sup-k8s-dkc01 and sup-k8s-tkc01.
#
#   .\kvat\Build-ProdCluster.ps1 -DryRun
#   .\kvat\Build-ProdCluster.ps1
#
# Nodes land on NTX-Production subnet k8s-prod (VLAN 510).
# The bastion is 10.150.110.14/23, so the aligned network is 10.150.110.0/23
# (10.150.110.0 through 10.150.111.255). The script turns IPAM on for that
# subnet only when Prism still has no ip_config. The ComputePLT subnet of the
# same name is left alone; the UUID below is the pin.
#
# Addresses outside the DHCP pool:
#   10.150.110.1 .2 .3     Palo Alto. Gateway is .2.
#   10.150.110.10          control-plane VIP
#   10.150.110.11-.12      MetalLB
#   10.150.110.14          bastion SUP-NS-PLVPBST01, already in use
#   10.150.110.250         left free for the Kemp load master
#   10.150.110.254         AHV DHCP server
# DHCP pool is 10.150.110.20-10.150.110.249. The 10.150.111.0/24 half is not used.
#
# Prism login is the local spadmin account. The password is the line after
# "spadmin" in .etd.txt. It is copied to the jump host for the run and removed
# when this script exits. It is not printed.
#
# One installer can run on the jump host. This script stops if sup-k8s-tkc01
# or any other nkp create still holds the bootstrap container.
# Kommander can sit at the end of the install waiting on ghcr.io OCI artifacts.
# The log is /home/administrator/clusters/sup-k8s-pkc01.log.

param(
    [string]$JumpHost = "administrator@10.150.101.160",
    [string]$IdentityFile = "$env:USERPROFILE\.ssh\id_ed25519",
    [string]$SecretFile = "",
    [string]$ClusterName = "sup-k8s-pkc01",
    [string]$PrismEndpoint = "https://10.0.7.40:9440",
    [string]$PrismUser = "spadmin",
    [string]$PrismElement = "NTX-Production",
    [string]$SubnetName = "k8s-prod",
    [string]$SubnetUuid = "8dbb2a92-fc8c-48a5-9632-a47453bc3889",
    [int]$VlanId = 510,
    [string]$SubnetIp = "10.150.110.0",
    [int]$PrefixLength = 23,
    [string]$Gateway = "10.150.110.2",
    [string]$DhcpServer = "10.150.110.254",
    [string]$PoolStart = "10.150.110.20",
    [string]$PoolEnd = "10.150.110.249",
    [string]$Dns1 = "10.1.4.116",
    [string]$Dns2 = "10.1.4.118",
    [string]$ApiVip = "10.150.110.10",
    [string]$LoadBalancerStart = "10.150.110.11",
    [string]$LoadBalancerEnd = "10.150.110.12",
    [string]$Bastion = "10.150.110.14",
    [string]$Reserved = "10.150.110.1,10.150.110.2,10.150.110.3,10.150.110.10,10.150.110.11,10.150.110.12,10.150.110.14,10.150.110.15,10.150.110.250,10.150.110.254",
    [string]$VmImage = "nkp-ubuntu-24.04-1.36.2-20261106210532",
    [string]$KubernetesVersion = "1.36.2",
    [string]$CsiStorageContainer = "k8s-volumes",
    [string]$BundleDir = "/home/administrator/nkp-image-work/nkp-v2.19.0/container-images",
    [string]$SshPublicKey = "/home/administrator/.ssh/id_ed25519.pub",
    [string]$WorkDir = "/home/administrator/clusters",
    [string]$Timeout = "4h",
    [int]$ControlPlaneReplicas = 3,
    [int]$ControlPlaneVcpus = 4,
    [int]$ControlPlaneMemory = 16,
    [int]$ControlPlaneDisk = 80,
    [int]$WorkerReplicas = 4,
    [int]$WorkerVcpus = 8,
    [int]$WorkerMemory = 32,
    [int]$WorkerDisk = 80,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $IdentityFile)) {
    Write-Error "SSH key not found: $IdentityFile"
}

$secretPath = Join-Path $PSScriptRoot "..\.etd.txt"
if ($SecretFile -and (Test-Path -LiteralPath $SecretFile)) {
    $secretPath = $SecretFile
}
if (-not (Test-Path -LiteralPath $secretPath)) {
    Write-Error "Secret file not found: $secretPath"
}

$secretLines = Get-Content -LiteralPath $secretPath
$prismPassword = $null
for ($i = 0; $i -lt $secretLines.Count; $i++) {
    if ($secretLines[$i].Trim() -eq $PrismUser -and ($i + 1) -lt $secretLines.Count) {
        $candidate = $secretLines[$i + 1].Trim()
        if ($candidate.Length -ge 20) {
            $prismPassword = $candidate
            break
        }
    }
}
if (-not $prismPassword) {
    Write-Error "No $PrismUser password on the line after that name in $secretPath"
}

$bundle = "$BundleDir/konvoy-image-bundle-v2.19.0.tar,$BundleDir/kommander-image-bundle-v2.19.0.tar"
$dryValue = "0"
if ($DryRun) { $dryValue = "1" }

$envLines = @(
    "DRY_RUN='$dryValue'",
    "CLUSTER_NAME='$ClusterName'",
    "PRISM_ENDPOINT='$PrismEndpoint'",
    "PRISM_USER='$PrismUser'",
    "PRISM_ELEMENT='$PrismElement'",
    "SUBNET_NAME='$SubnetName'",
    "SUBNET_UUID='$SubnetUuid'",
    "VLAN_ID='$VlanId'",
    "SUBNET_IP='$SubnetIp'",
    "PREFIX_LENGTH='$PrefixLength'",
    "GATEWAY='$Gateway'",
    "DHCP_SERVER='$DhcpServer'",
    "POOL_START='$PoolStart'",
    "POOL_END='$PoolEnd'",
    "DNS1='$Dns1'",
    "DNS2='$Dns2'",
    "API_VIP='$ApiVip'",
    "LB_START='$LoadBalancerStart'",
    "LB_END='$LoadBalancerEnd'",
    "BASTION='$Bastion'",
    "RESERVED='$Reserved'",
    "VM_IMAGE='$VmImage'",
    "K8S_VERSION='$KubernetesVersion'",
    "CSI_CONTAINER='$CsiStorageContainer'",
    "BUNDLE='$bundle'",
    "SSH_PUB='$SshPublicKey'",
    "WORKDIR='$WorkDir'",
    "TIMEOUT='$Timeout'",
    "CP_REPLICAS='$ControlPlaneReplicas'",
    "CP_VCPUS='$ControlPlaneVcpus'",
    "CP_MEMORY='$ControlPlaneMemory'",
    "CP_DISK='$ControlPlaneDisk'",
    "WORKER_REPLICAS='$WorkerReplicas'",
    "WORKER_VCPUS='$WorkerVcpus'",
    "WORKER_MEMORY='$WorkerMemory'",
    "WORKER_DISK='$WorkerDisk'"
)
foreach ($line in $envLines) {
    if ($line -match '[^A-Za-z0-9_=''./:,-]') {
        Write-Error "A build setting has a character this script will not pass to the jump host."
    }
}

$bash = @'
#!/bin/bash
set -euo pipefail
umask 077

PASSFILE=/home/administrator/.nkp-pc-pass
ENVFILE=/tmp/nkp-prod.env
PY=/tmp/nkp-prod-prism.py

cleanup() {
  rm -f "$PASSFILE" "$ENVFILE" "$PY" /tmp/build-prod-cluster.sh
}
trap cleanup EXIT

set -a
# shellcheck disable=SC1090
source "$ENVFILE"
set +a

mkdir -p "$WORKDIR"
LOG="$WORKDIR/${CLUSTER_NAME}.log"
PIDFILE="$WORKDIR/${CLUSTER_NAME}.pid"
KUBECONFIG_OUT="$WORKDIR/${CLUSTER_NAME}.conf"

echo "CLUSTER $CLUSTER_NAME"
echo "DRY_RUN $DRY_RUN"
echo "JUMP $(hostname) $(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [[ ! -s "$PASSFILE" ]]; then
  echo "FAIL  prism password file is missing on the jump host"
  exit 1
fi
if [[ ! -x /usr/local/bin/nkp ]]; then
  echo "FAIL  /usr/local/bin/nkp is missing"
  exit 1
fi
if [[ ! -f "$SSH_PUB" ]]; then
  echo "FAIL  SSH public key missing: $SSH_PUB"
  exit 1
fi
IFS=',' read -r BUNDLE_KONVOY BUNDLE_KOMMANDER <<< "$BUNDLE"
for f in "$BUNDLE_KONVOY" "$BUNDLE_KOMMANDER"; do
  if [[ ! -s "$f" ]]; then
    echo "FAIL  image bundle missing: $f"
    exit 1
  fi
done

avail=$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')
if [[ "$avail" -lt 20 ]]; then
  echo "FAIL  only ${avail}G free on /. The image bundles need more than 20G."
  exit 1
fi
if [[ "$avail" -lt 45 ]]; then
  echo "WARN  ${avail}G free on /. The dev build used about 15G in Docker."
else
  echo "PASS  disk ${avail}G free"
fi

if ! docker info >/dev/null 2>&1; then
  echo "FAIL  docker is not usable by this account"
  exit 1
fi
echo "PASS  docker"

if docker ps -a --format '{{.Names}}' | grep -q '^konvoy-capi-bootstrapper'; then
  echo "FAIL  konvoy-capi-bootstrapper container exists. One installer can run at a time."
  exit 1
fi
if pgrep -af "nkp create cluster|konvoy create cluster" | grep -v -E "pgrep|build-prod-cluster" >/dev/null; then
  echo "WARN  another nkp create is still running. Its bootstrap cluster is already gone, so this create will start."
  pgrep -af "nkp create cluster|konvoy create cluster" | grep -v pgrep || true
fi
echo "PASS  installer slot is free"

if [[ -f "$PIDFILE" ]]; then
  old=$(cat "$PIDFILE" || true)
  if [[ -n "$old" ]] && kill -0 "$old" 2>/dev/null; then
    echo "FAIL  $CLUSTER_NAME create already running as pid $old"
    exit 1
  fi
fi
if [[ -f "$KUBECONFIG_OUT" ]]; then
  echo "FAIL  $KUBECONFIG_OUT already exists"
  exit 1
fi

if ping -c 1 -W 2 "$GATEWAY" >/dev/null 2>&1; then
  echo "PASS  gateway $GATEWAY answers"
else
  echo "FAIL  gateway $GATEWAY does not answer"
  exit 1
fi
if ping -c 1 -W 2 "$BASTION" >/dev/null 2>&1; then
  echo "PASS  bastion $BASTION answers"
else
  echo "WARN  bastion $BASTION does not answer"
fi
if timeout 3 bash -c "echo >/dev/tcp/${API_VIP}/6443" >/dev/null 2>&1; then
  echo "FAIL  $API_VIP:6443 is already open"
  exit 1
fi
echo "PASS  $API_VIP:6443 is closed"

cat > "$PY" << 'PY'
import json, os, ssl, sys, time, urllib.error, urllib.request, base64

password = open("/home/administrator/.nkp-pc-pass", "rb").read().strip()
user = os.environ["PRISM_USER"].encode()
secret = password.decode()
token = base64.b64encode(user + b":" + password).decode()
base = os.environ["PRISM_ENDPOINT"].rstrip("/")
ctx = ssl._create_unverified_context()
dry = os.environ.get("DRY_RUN") == "1"

def redact(text):
    return text.replace(secret, "***")

def call(method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={
            "Authorization": "Basic " + token,
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=120) as resp:
            raw = resp.read().decode() or "{}"
            return resp.status, json.loads(raw)
    except urllib.error.HTTPError as exc:
        err = redact(exc.read().decode("utf-8", "replace")[:800])
        sys.stderr.write("HTTP %s %s\n%s\n" % (exc.code, path, err))
        sys.exit(1)

def ip_to_int(ip):
    n = 0
    for part in ip.split("."):
        n = (n << 8) | int(part)
    return n

def in_range(ip, start, end):
    return ip_to_int(start) <= ip_to_int(ip) <= ip_to_int(end)

code, me = call("GET", "/api/nutanix/v3/users/me")
print("PASS  prism %s %s" % (code, (me.get("status") or {}).get("name") or (me.get("metadata") or {}).get("name") or "ok"))

code, images = call("POST", "/api/nutanix/v3/images/list", {"kind": "image", "length": 200})
wanted = os.environ["VM_IMAGE"]
found = False
for ent in images.get("entities") or []:
    name = (ent.get("spec") or {}).get("name") or (ent.get("status") or {}).get("name")
    if name == wanted:
        found = True
        break
if not found:
    sys.stderr.write("FAIL  vm image not in Prism: %s\n" % wanted)
    sys.exit(1)
print("PASS  image %s" % wanted)

code, subnet = call("GET", "/api/nutanix/v3/subnets/" + os.environ["SUBNET_UUID"])
spec = subnet.get("spec") or {}
res = spec.get("resources") or {}
meta = subnet.get("metadata") or {}
cluster = (spec.get("cluster_reference") or {}).get("name")
if spec.get("name") != os.environ["SUBNET_NAME"]:
    sys.stderr.write("FAIL  subnet %s is named %s\n" % (os.environ["SUBNET_UUID"], spec.get("name")))
    sys.exit(1)
if str(res.get("vlan_id")) != os.environ["VLAN_ID"]:
    sys.stderr.write("FAIL  subnet vlan is %s\n" % res.get("vlan_id"))
    sys.exit(1)
if cluster != os.environ["PRISM_ELEMENT"]:
    sys.stderr.write("FAIL  subnet cluster is %s\n" % cluster)
    sys.exit(1)

pool = os.environ["POOL_START"] + " " + os.environ["POOL_END"]
reserved = [ip for ip in os.environ["RESERVED"].split(",") if ip]
for ip in reserved:
    if in_range(ip, os.environ["POOL_START"], os.environ["POOL_END"]):
        sys.stderr.write("FAIL  reserved address %s is inside the DHCP pool\n" % ip)
        sys.exit(1)
if os.environ["GATEWAY"] not in reserved:
    sys.stderr.write("FAIL  gateway is not in the reserved list\n")
    sys.exit(1)

expected = {
    "subnet_ip": os.environ["SUBNET_IP"],
    "prefix_length": int(os.environ["PREFIX_LENGTH"]),
    "default_gateway_ip": os.environ["GATEWAY"],
    "dhcp_server_address": {"ip": os.environ["DHCP_SERVER"]},
    "pool_list": [{"range": pool}],
    "dhcp_options": {"domain_name_server_list": [os.environ["DNS1"], os.environ["DNS2"]]},
}
current = res.get("ip_config")
if current:
    diffs = []
    for key in ("subnet_ip", "prefix_length", "default_gateway_ip"):
        if current.get(key) != expected[key]:
            diffs.append("%s=%s" % (key, current.get(key)))
    got_pool = [p.get("range") for p in (current.get("pool_list") or [])]
    if got_pool != [pool]:
        diffs.append("pool=%s" % got_pool)
    got_dhcp = ((current.get("dhcp_server_address") or {}).get("ip"))
    if got_dhcp != os.environ["DHCP_SERVER"]:
        diffs.append("dhcp=%s" % got_dhcp)
    got_dns = ((current.get("dhcp_options") or {}).get("domain_name_server_list")) or []
    if got_dns != [os.environ["DNS1"], os.environ["DNS2"]]:
        diffs.append("dns=%s" % got_dns)
    if diffs:
        sys.stderr.write("FAIL  k8s-prod IPAM does not match this build: %s\n" % ", ".join(diffs))
        sys.exit(1)
    print("PASS  subnet IPAM already matches")
    sys.exit(0)

print("PLAN  enable IPAM on %s vlan %s" % (os.environ["SUBNET_NAME"], os.environ["VLAN_ID"]))
print("PLAN  network %s/%s gateway %s" % (os.environ["SUBNET_IP"], os.environ["PREFIX_LENGTH"], os.environ["GATEWAY"]))
print("PLAN  dhcp %s pool %s" % (os.environ["DHCP_SERVER"], pool))
if dry:
    sys.exit(0)

body = {
    "api_version": "3.1",
    "metadata": {
        "kind": "subnet",
        "uuid": os.environ["SUBNET_UUID"],
        "spec_version": meta.get("spec_version"),
    },
    "spec": {
        "name": spec.get("name"),
        "cluster_reference": spec.get("cluster_reference"),
        "resources": {
            "subnet_type": res.get("subnet_type"),
            "vlan_id": res.get("vlan_id"),
            "vswitch_name": res.get("vswitch_name"),
            "virtual_switch_uuid": res.get("virtual_switch_uuid"),
            "ip_config": expected,
        },
    },
}
code, result = call("PUT", "/api/nutanix/v3/subnets/" + os.environ["SUBNET_UUID"], body)
task = ((result.get("status") or {}).get("execution_context") or {}).get("task_uuid")
if task:
    deadline = time.time() + 180
    state = "PENDING"
    while time.time() < deadline:
        tcode, task_body = call("GET", "/api/nutanix/v3/tasks/" + task)
        state = (task_body.get("status") or "")
        if state in ("SUCCEEDED", "FAILED", "ABORTED", "SUSPENDED"):
            break
        time.sleep(3)
    print("TASK  %s %s" % (task, state))
    if state != "SUCCEEDED":
        msg = redact(json.dumps(task_body.get("error_detail") or task_body.get("error_code") or "")[:400])
        sys.stderr.write("FAIL  subnet update %s %s\n" % (state, msg))
        sys.exit(1)
else:
    print("TASK  put returned %s without a task uuid" % code)

code, subnet = call("GET", "/api/nutanix/v3/subnets/" + os.environ["SUBNET_UUID"])
got = ((subnet.get("spec") or {}).get("resources") or {}).get("ip_config") or {}
if got.get("default_gateway_ip") != os.environ["GATEWAY"] or got.get("subnet_ip") != os.environ["SUBNET_IP"]:
    sys.stderr.write("FAIL  subnet read-back does not show the new IPAM\n")
    sys.exit(1)
print("PASS  subnet IPAM enabled")
PY

python3 "$PY"

if [[ "$DRY_RUN" == "1" ]]; then
  echo "DRY RUN would run:"
  echo "nkp create cluster nutanix --self-managed --airgapped --bundle $BUNDLE --cluster-name $CLUSTER_NAME --endpoint $PRISM_ENDPOINT --insecure --kubernetes-version $K8S_VERSION --vm-image $VM_IMAGE --control-plane-endpoint-ip $API_VIP --kubernetes-service-load-balancer-ip-range ${LB_START}-${LB_END} --control-plane-prism-element-cluster $PRISM_ELEMENT --worker-prism-element-cluster $PRISM_ELEMENT --control-plane-subnets $SUBNET_NAME --worker-subnets $SUBNET_NAME --control-plane-replicas $CP_REPLICAS --control-plane-vcpus $CP_VCPUS --control-plane-memory $CP_MEMORY --control-plane-disk-size $CP_DISK --worker-replicas $WORKER_REPLICAS --worker-vcpus $WORKER_VCPUS --worker-memory $WORKER_MEMORY --worker-disk-size $WORKER_DISK --csi-storage-container $CSI_CONTAINER --ssh-public-key-file $SSH_PUB --timeout $TIMEOUT"
  echo "RESULT DRY-RUN"
  exit 0
fi

if [[ -f "$LOG" ]]; then
  mv -f "$LOG" "$LOG.$(date -u +%Y%m%dT%H%M%SZ)"
fi

export NUTANIX_USER="$PRISM_USER"
export NUTANIX_PASSWORD
NUTANIX_PASSWORD="$(cat "$PASSFILE")"

cd "$WORKDIR"
setsid nohup nkp create cluster nutanix \
  --self-managed \
  --airgapped \
  --bundle "$BUNDLE" \
  --cluster-name "$CLUSTER_NAME" \
  --endpoint "$PRISM_ENDPOINT" \
  --insecure \
  --kubernetes-version "$K8S_VERSION" \
  --vm-image "$VM_IMAGE" \
  --control-plane-endpoint-ip "$API_VIP" \
  --kubernetes-service-load-balancer-ip-range "${LB_START}-${LB_END}" \
  --control-plane-prism-element-cluster "$PRISM_ELEMENT" \
  --worker-prism-element-cluster "$PRISM_ELEMENT" \
  --control-plane-subnets "$SUBNET_NAME" \
  --worker-subnets "$SUBNET_NAME" \
  --control-plane-replicas "$CP_REPLICAS" \
  --control-plane-vcpus "$CP_VCPUS" \
  --control-plane-memory "$CP_MEMORY" \
  --control-plane-disk-size "$CP_DISK" \
  --worker-replicas "$WORKER_REPLICAS" \
  --worker-vcpus "$WORKER_VCPUS" \
  --worker-memory "$WORKER_MEMORY" \
  --worker-disk-size "$WORKER_DISK" \
  --csi-storage-container "$CSI_CONTAINER" \
  --ssh-public-key-file "$SSH_PUB" \
  --timeout "$TIMEOUT" \
  > "$LOG" 2>&1 < /dev/null &
echo $! > "$PIDFILE"
sleep 3
pid=$(cat "$PIDFILE")
if ! kill -0 "$pid" 2>/dev/null; then
  echo "FAIL  nkp create exited immediately. Log tail:"
  tail -n 40 "$LOG" | grep -v -i -E 'password|NUTANIX_PASSWORD' || true
  exit 1
fi
echo "PASS  started pid $pid"
echo "LOG   $LOG"
echo "RESULT STARTED"
'@

$utf8 = New-Object System.Text.UTF8Encoding $false
$localPass = Join-Path $env:TEMP ("nkp-pc-pass-" + [guid]::NewGuid().ToString("n"))
$localEnv = Join-Path $env:TEMP ("nkp-prod-env-" + [guid]::NewGuid().ToString("n"))
$localBash = Join-Path $env:TEMP ("build-prod-cluster-" + [guid]::NewGuid().ToString("n") + ".sh")
$ssh = @("-i", $IdentityFile, "-o", "BatchMode=yes", "-o", "ConnectTimeout=20")
$script:BuildExit = 1

try {
    [System.IO.File]::WriteAllText($localPass, $prismPassword, $utf8)
    [System.IO.File]::WriteAllText($localEnv, (($envLines -join "`n") + "`n"), $utf8)
    $bashUnix = $bash -replace "`r`n", "`n" -replace "`r", "`n"
    [System.IO.File]::WriteAllText($localBash, $bashUnix, $utf8)

    & scp @ssh $localPass "${JumpHost}:/home/administrator/.nkp-pc-pass"
    if ($LASTEXITCODE -ne 0) { Write-Error "failed to copy the Prism password file" }
    & scp @ssh $localEnv "${JumpHost}:/tmp/nkp-prod.env"
    if ($LASTEXITCODE -ne 0) { Write-Error "failed to copy the build settings" }
    & scp @ssh $localBash "${JumpHost}:/tmp/build-prod-cluster.sh"
    if ($LASTEXITCODE -ne 0) { Write-Error "failed to copy the build script" }

    & ssh @ssh $JumpHost "chmod 600 /home/administrator/.nkp-pc-pass /tmp/nkp-prod.env /tmp/build-prod-cluster.sh && bash /tmp/build-prod-cluster.sh"
    $script:BuildExit = $LASTEXITCODE
}
finally {
    foreach ($path in @($localPass, $localEnv, $localBash)) {
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force
        }
    }
    & ssh @ssh $JumpHost "rm -f /home/administrator/.nkp-pc-pass /tmp/nkp-prod.env /tmp/nkp-prod-prism.py /tmp/build-prod-cluster.sh" | Out-Null
}

exit $script:BuildExit
