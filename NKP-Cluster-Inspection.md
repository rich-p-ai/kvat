# NKP cluster inspection

Pulaski (PLV). Inspected 29 Oct 2026 from the jump host SUP-NS-PLVUBJ01 (`10.150.101.160`). Networks are the VLAN list recorded during that inspection.

No NKP cluster is running. Nothing in the Kubernetes endpoint, platform, or k8s-prod ranges accepted the API on port 6443. The jump host has no kubeconfig. The six addresses that answered SSH are Palo Alto firewall gateways, not cluster nodes.

| Result | Value |
|---|---|
| Kubernetes APIs on 6443 | 0 |
| Gateway SSH listeners | 6 |
| Prism Central | pc.7.5.1.8 at `https://10.0.7.40:9440/` |

The build that follows this inspection is in `NKP-NAI-Cluster-Build-Spec.md`.

## Networks from the 29 Oct 2026 inspection

VLAN names and prefixes are as written in the file. The probe column is what the jump host observed. Scans covered every address in the probed prefixes. Timeout was 0.4 seconds per port.

| VLAN | Name | Prefix in file | Probe result |
|---|---|---|---|
| 115 | DMZ | Not recorded | Not probed |
| 120 | PCI management | Not recorded | Not probed |
| 122 | PCI servers | Not recorded | Not probed |
| 150 | Prod servers | 10.150.100.1/23 | Jump host 10.150.101.160 lives here |
| 152 | Test servers | 10.150.102.1/24 | Not probed |
| 153 | Dev servers | 10.150.103.1/24 | Not probed |
| 154 | Kubernetes endpoints | 10.150.104.2/24 | No listeners on 443 or 6443 |
| 505 | sc-platform | 10.150.105.2/24 | No listeners on 443 or 6443 |
| 510 | k8s-prod | 10.150.110.2/23 | No listeners on 6443 |
| 515 | k8s-test | 10.150.115.2/23 | Not probed |
| 520 | k8s-dev | 10.150.120.2/23 | Not probed |
| 525 | ai-prod | 10.150.125.2/23 | Not probed |
| 530 | ai-test | 10.150.130.2/23 | Not probed |
| 535 | ai-dev | 10.150.135.2/23 | Not probed |
| 540 | ai-sandbox | 10.150.140.2/24 | Not probed |
| 545 | ai-cyber | 10.150.145.2/24 | Not probed |

Ports checked:

| Prefix | Ports |
|---|---|
| 10.150.104.0/24 | 22, 443, 6443 |
| 10.150.105.0/24 | 443, 6443 |
| 10.150.110.0/23 | 6443 on both 10.150.110.0/24 and 10.150.111.0/24 |

## Hosts that answered

Every SSH hit presented `OpenSSH_9.1 PKIX[13.5]`, a Palo Alto firewall interface. `.2` is the gateway address recorded for those VLANs. Do not assign `.1`, `.2`, or `.3` to VMs or to Kubernetes.

| Address | Port | Role |
|---|---|---|
| 10.150.104.1 | 22 | Kubernetes-endpoints gateway |
| 10.150.104.2 | 22 | Kubernetes-endpoints gateway VIP. Port 6443 refused |
| 10.150.104.3 | 22 | Kubernetes-endpoints gateway |
| 10.150.110.1 | 22 | k8s-prod gateway |
| 10.150.110.2 | 22 | k8s-prod gateway VIP |
| 10.150.110.3 | 22 | k8s-prod gateway |
| 10.0.7.40 | 9440 | Prism Central. Port 443 on this address is closed. Port 80 redirects to 9440 |

## Jump host

SUP-NS-PLVUBJ01, Ubuntu 24.04.5, address 10.150.101.160 on VLAN 150. Client tools were confirmed after the install finished. Docker has no containers. Cgroups v2 is already enabled.

The VM is 2 vCPU, about 8 GiB memory, and a 28 GiB disk with 19 GiB free. That is too small to build an NKP node image. The resize request is 4 vCPU, 16 GiB memory, and a 150 GiB disk, then grow `ubuntu-vg/ubuntu-lv` on `/`.

| Tool | State | Notes |
|---|---|---|
| Docker | 29.1.3 | Installed. No containers running |
| kubectl | 1.35.9 | Snap from Canonical |
| Helm | 3.22.1 | Installed at `/usr/local/bin/helm` |
| yq | 4.49.2 | Mike Farah snap |
| OpenTofu | 1.13.2 | Classic snap |
| Git, jq, curl | Present | git 2.43.0, jq 1.7, curl 8.5.0 |
| NKP CLI | Missing | Portal download. Not on this host |
| kubeconfig | Missing | No `~/.kube` and no cluster context |

## Before NAI

NAI is installed onto an NKP cluster. Prism Central pc.7.5.1.8 is reachable and meets the 7.5 baseline, but the management cluster has not been created. Still required:

1. Download the NKP CLI for Linux x86_64 from the Nutanix Support Portal onto this jump host.
2. Resize the jump host so the node-image build has disk and CPU.
3. Reserve a control-plane VIP and load-balancer addresses in 10.150.104.0/24, outside the DHCP pool and outside `.1`, `.2`, and `.3`.
4. Confirm AOS is 7.3 or newer. Prism Central version does not answer that.
