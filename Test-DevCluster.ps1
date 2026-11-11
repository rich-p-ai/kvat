# Tests the Pulaski dev NKP cluster sup-k8s-dkc01 from the jump host.
# The API is 10.150.120.10:6443 on VLAN 520. The kind bootstrap kubeconfig is ignored.
#
#   .\kvat\Test-DevCluster.ps1
#   .\kvat\Test-DevCluster.ps1 -ExpectedNodes 7

param(
    [string]$JumpHost = "administrator@10.150.101.160",
    [string]$IdentityFile = "$env:USERPROFILE\.ssh\id_ed25519",
    [string]$ClusterName = "sup-k8s-dkc01",
    [string]$ApiVip = "10.150.120.10",
    [string]$Gateway = "10.150.120.2",
    [string]$LoadBalancerStart = "10.150.120.11",
    [string]$LoadBalancerEnd = "10.150.120.12",
    [string]$Bastion = "10.150.120.14",
    [int]$ExpectedNodes = 7,
    [int]$ExpectedControlPlanes = 3
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $IdentityFile)) {
    Write-Error "SSH key not found: $IdentityFile"
}

$bash = @'
set +e
CLUSTER="__CLUSTER__"
API="__API__"
GATEWAY="__GATEWAY__"
LB1="__LB1__"
LB2="__LB2__"
BASTION="__BASTION__"
EXPECTED_NODES=__EXPECTED_NODES__
EXPECTED_CP=__EXPECTED_CP__
fail=0

check() {
  local result="$1" name="$2" detail="$3"
  printf "%-4s  %-22s  %s\n" "$result" "$name" "$detail"
  if [ "$result" = "FAIL" ]; then
    fail=1
  fi
}

tcp_open() {
  timeout 3 bash -c "echo >/dev/tcp/$1/$2" >/dev/null 2>&1
}

echo "CLUSTER $CLUSTER"
echo "JUMP $(hostname) $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo

if ping -c 1 -W 2 "$GATEWAY" >/dev/null 2>&1; then
  check PASS gateway "$GATEWAY answers"
else
  check FAIL gateway "$GATEWAY does not answer"
fi

if ping -c 1 -W 2 "$BASTION" >/dev/null 2>&1 && tcp_open "$BASTION" 22; then
  check PASS bastion "$BASTION SSH is open"
else
  check FAIL bastion "$BASTION does not accept SSH"
fi

if tcp_open "$API" 6443; then
  check PASS api "$API:6443 is open"
else
  check FAIL api "$API:6443 is closed"
fi

for lb in "$LB1" "$LB2"; do
  if tcp_open "$lb" 443; then
    check PASS load-balancer "$lb:443 is open"
  else
    check WARN load-balancer "$lb:443 is closed"
  fi
done

kube=""
for candidate in \
  "/home/administrator/clusters/${CLUSTER}.conf" \
  "/home/administrator/${CLUSTER}.conf" \
  "/home/administrator/.kube/config"
do
  if [ -f "$candidate" ]; then
    kube="$candidate"
    break
  fi
done

if [ -z "$kube" ]; then
  check FAIL kubeconfig "no ${CLUSTER} kubeconfig on the jump host"
  echo
  if [ "$fail" -eq 0 ]; then
    echo "RESULT PASS"
    exit 0
  fi
  echo "RESULT FAIL"
  exit 1
fi

check PASS kubeconfig "$kube"
export KUBECONFIG="$kube"

if ! kubectl cluster-info >/dev/null 2>&1; then
  check FAIL api-auth "kubectl cannot use $kube"
  echo
  echo "RESULT FAIL"
  exit 1
fi
check PASS api-auth "kubectl connected"

nodes=$(kubectl get nodes --no-headers 2>/dev/null)
ready=$(printf "%s\n" "$nodes" | awk '$2=="Ready"{c++} END{print c+0}')
cp=$(printf "%s\n" "$nodes" | awk '$3 ~ /control-plane/{c++} END{print c+0}')
total=$(printf "%s\n" "$nodes" | awk 'NF{c++} END{print c+0}')

if [ "$ready" -eq "$EXPECTED_NODES" ] && [ "$cp" -ge "$EXPECTED_CP" ]; then
  check PASS nodes "$ready/$total Ready, $cp control-plane"
else
  check FAIL nodes "$ready/$total Ready, $cp control-plane; expected $EXPECTED_NODES Ready and at least $EXPECTED_CP control-plane"
  printf "%s\n" "$nodes" | sed 's/^/      /'
fi

bad_pods=$(kubectl get pods -A --no-headers 2>/dev/null | awk '
  $4=="Completed" || $4=="Succeeded" { next }
  {
    split($3, r, "/")
    if ($4 != "Running" || r[1] != r[2]) print
  }
')
bad_count=$(printf "%s\n" "$bad_pods" | awk 'NF{c++} END{print c+0}')
if [ "$bad_count" -eq 0 ]; then
  check PASS pods "all pods Running or Completed"
else
  check FAIL pods "$bad_count pods are not ready"
  printf "%s\n" "$bad_pods" | head -20 | sed 's/^/      /'
fi

sc=$(kubectl get sc --no-headers 2>/dev/null)
if printf "%s\n" "$sc" | awk 'NF{found=1} END{exit !found}'; then
  if printf "%s\n" "$sc" | grep -E -q "nutanix|k8s-volumes"; then
    check PASS storage "Nutanix storage class is present"
  else
    check WARN storage "storage classes exist, none named for Nutanix"
    printf "%s\n" "$sc" | sed 's/^/      /'
  fi
else
  check FAIL storage "no storage classes"
fi

echo
if [ "$fail" -eq 0 ]; then
  echo "RESULT PASS"
  exit 0
fi
echo "RESULT FAIL"
exit 1
'@

$bash = $bash.Replace("__CLUSTER__", $ClusterName).
    Replace("__API__", $ApiVip).
    Replace("__GATEWAY__", $Gateway).
    Replace("__LB1__", $LoadBalancerStart).
    Replace("__LB2__", $LoadBalancerEnd).
    Replace("__BASTION__", $Bastion).
    Replace("__EXPECTED_NODES__", "$ExpectedNodes").
    Replace("__EXPECTED_CP__", "$ExpectedControlPlanes")

$bash = $bash -replace "`r`n", "`n" -replace "`r", "`n"
$b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($bash))
ssh -i $IdentityFile -o BatchMode=yes -o ConnectTimeout=15 $JumpHost "echo $b64 | base64 -d | bash"
exit $LASTEXITCODE
