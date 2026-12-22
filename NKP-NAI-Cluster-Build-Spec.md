# NKP and NAI cluster build spec

Pulaski (PLV). Written 29 Oct 2026 from the jump host, Prism Central, and the VLAN list recorded during that inspection.

This is the spec to build two clusters: an NKP management cluster, then an NKP workload cluster for Nutanix Enterprise AI. NAI requires an NKP Pro or Ultimate license, so both clusters are sized for Pro. Starting on Starter node sizes and adding Pro later will run the platform out of memory.

Values marked **TBD** are not in Prism yet and have to be filled in before `nkp create cluster`.

## Already in place

| Item | Value |
|---|---|
| Prism Central | `https://10.0.7.40:9440/` |
| Prism Central version | pc.7.5.1.8 |
| Jump host | SUP-NS-PLVUBJ01, Ubuntu 24.04.5 |
| Jump host address | 10.150.101.160 on VLAN 150 |
| Docker | 29.1.3 |
| kubectl | 1.35.9 |
| Helm | 3.22.1 |
| yq | 4.49.2 |
| OpenTofu | 1.13.2 |
| Cgroups | v2 |

## Fill in before the build

| Item | Required value |
|---|---|
| AOS | 7.3 or newer. Not confirmed on this cluster. |
| Prism Element cluster name | Exact name shown in Prism Central. |
| AHV subnet names | Exact Prism names for VLANs 505, 154, and 525. |
| Storage container | Container NKP will use for the Nutanix CSI volume. |
| NKP release | Linux x86_64 CLI and matching node image from the Nutanix Support Portal. |
| NKP license | Pro or Ultimate, applied to the management cluster before NAI. |
| Nutanix Files | 5.1 or newer, for the NFS storage class. SUP-FS-PLVNTX01 (10.0.7.84) is the Files VM in this site. Confirm its version. |
| Docker Hub token | Issued with the NAI download. NAI images are in Nutanix's private repository. |
| GPU | Model, passthrough or vGPU profile, and which Prism Element hosts have the cards. |
| DNS names | One name for the NKP dashboard and one name for the NAI endpoint, plus a TLS certificate for the NAI name. |

## Jump host

Resize SUP-NS-PLVUBJ01 before the build. It is 2 vCPU, 8 GiB memory, and a 28 GiB disk with 19 GiB free. NKP image builds need 4 vCPU, 8 GiB memory, and 100 GiB free.

| Resource | Build size |
|---|---|
| vCPU | 4 |
| Memory | 16 GiB |
| Disk | 150 GiB |

After Prism expands the disk, grow LVM volume `ubuntu-vg/ubuntu-lv` mounted on `/`.

Install the NKP CLI on this host. It is not there today. The portal download is the only supported source.

## Networks

Use these VLANs from the 29 Oct 2026 inspection. Node addresses come from AHV IPAM DHCP. Control-plane and load-balancer addresses are reserved static addresses and must sit outside the DHCP pool.

| VLAN | Name | Prefix | Use |
|---|---|---|---|
| 150 | Prod servers | 10.150.100.0/23 | Jump host only. 10.150.101.160. |
| 505 | sc-platform | 10.150.105.0/24 | Management cluster nodes. |
| 154 | Kubernetes endpoints | 10.150.104.0/24 | Control-plane VIPs and MetalLB pools. |
| 525 | ai-prod | 10.150.125.0/23 | NAI workload cluster nodes, including GPU nodes. |
| 510 | k8s-prod | 10.150.110.0/23 | Leave for a later general workload cluster. Do not place NAI here. |

Gateways .1, .2, and .3 on 10.150.104.0/24 and 10.150.110.0/23 answer SSH with a Palo Alto banner. Do not assign those addresses to VMs or to Kubernetes. Port 6443 is not open anywhere in the endpoint or k8s-prod ranges, so no cluster exists yet.

### Addresses to reserve on VLAN 154

Reserve six static addresses in AHV IPAM on the Kubernetes endpoints subnet. Pick addresses that are not .1, .2, or .3.

| Address | Count | Consumer |
|---|---|---|
| Management control-plane VIP | 1 | NKP management API |
| Management MetalLB pool | 2 | NKP dashboard and platform services |
| NAI control-plane VIP | 1 | Workload cluster API |
| NAI MetalLB pool | 2 | NAI endpoint and a spare |

Record the chosen addresses here before the build:

| Role | IP | DNS name |
|---|---|---|
| Management control-plane VIP | TBD | none |
| Management MetalLB range | TBD-TBD | NKP dashboard name TBD |
| NAI control-plane VIP | TBD | none |
| NAI MetalLB range | TBD-TBD | NAI name TBD |

## Cluster 1: NKP management

Self-managed production management cluster. No application workloads and no GPUs on this cluster.

| Pool | Count | vCPU | Memory | Disk each | Network |
|---|---|---|---|---|---|
| Control plane | 3 | 4 | 16 GiB | 80 GiB | VLAN 505, DHCP |
| Workers | 4 | 8 | 32 GiB | 80 GiB | VLAN 505, DHCP |

Totals: 7 VMs, 44 vCPU, 176 GiB memory, 560 GiB disk.

| Setting | Value |
|---|---|
| Cluster name | `nkp-mgmt` |
| Kubernetes control-plane endpoint | Management VIP on VLAN 154 |
| Load-balancer range | Management MetalLB range on VLAN 154 |
| Prism endpoint | `https://10.0.7.40:9440` |
| Image | NKP node image for this release. Keep the portal file name. |
| CSI | Nutanix volume on the storage container named above |
| Replicas | 3 control plane, 4 workers |
| Placement | Anti-affinity so the three control-plane VMs are not on one host |

## Cluster 2: NAI workload

Managed by `nkp-mgmt`. This is the cluster that runs Nutanix Enterprise AI.

| Pool | Count | vCPU | Memory | Disk each | Network | Notes |
|---|---|---|---|---|---|---|
| Control plane | 3 | 4 | 12 GiB | 80 GiB | VLAN 525, DHCP | Pro managed-cluster size |
| Platform workers | 3 | 10 | 16 GiB | 80 GiB | VLAN 525, DHCP | NAI minimum is 10 vCPU and 16 GiB. The NKP default of 8 vCPU is too small. |
| GPU workers | 1 | 20 | 40 GiB | 300 GiB | VLAN 525, DHCP | One GPU with at least 24 GiB VRAM, sized for an 8B model. Add cards only on this node. |

Totals for the first endpoint: 7 VMs, 62 vCPU, 124 GiB memory, 780 GiB disk, plus one GPU.

| Setting | Value |
|---|---|
| Cluster name | `nkp-ai-prod` |
| Control-plane endpoint | NAI VIP on VLAN 154 |
| Load-balancer range | NAI MetalLB range on VLAN 154. One address is the NAI service. |
| Image | Ubuntu NKP image when the release's Rocky image has no NVIDIA driver. GPU nodes need that Ubuntu image. |
| GPU operator | Enabled from the NKP catalog after the node pool exists |
| Extra address | One more MetalLB address if a second NAI endpoint is added |

GPU rule of thumb from the NAI design: start at 8 vCPU, 24 GiB memory, and 300 GiB disk, then add 16 GiB memory per GPU and 8 vCPU per endpoint. The table above is that rule for one endpoint and one GPU, rounded to the published 20 vCPU / 40 GiB example. A model that needs more than one GPU must have every card on the same worker. A second copy of the same endpoint goes on a second GPU worker.

## Storage for NAI

| Class | Access | Used for |
|---|---|---|
| `nutanix-volume` | RWO block | PostgreSQL, ClickHouse, and the rest of the NAI control plane |
| `nai-nfs-storage` | RWX NFS | Model cache and OpenTelemetry. The StorageClass name must be `nai-nfs-storage`. |

NFS comes from Nutanix Files. Dynamic provisioning needs the Files CSI secret and a REST API user on Files. Static provisioning needs a pre-created NFS export instead.

## Catalog applications before NAI

Enable these on `nkp-ai-prod` from the NKP catalog. Cert-manager and several of the others are already present on a Pro cluster. Confirm versions rather than installing a second copy.

| Application | Minimum |
|---|---|
| Cert-manager | 1.17.2 |
| Prometheus monitoring | 82.13.6 |
| OpenTelemetry operator | 0.114.1 |
| Envoy Gateway | 1.8.1 |
| CloudNativePG operator | 0.28.0 |
| LeaderWorkerSet | 0.8.0 |
| KServe | 0.19.0 |
| NVIDIA GPU operator | Current catalog release, driver enabled if the image has no driver |

NAI itself is then enabled from the catalog, or installed with the `nai-operators` and `nai-core` Helm charts, version matching the NAI release. Both charts use namespace `nai-system`, storage class `nutanix-volume`, the RWX class `nai-nfs-storage` on `nai-core`, and the image pull secret created from the Docker Hub token.

## Build order

1. Confirm AOS, the Prism Element name, subnet names, storage container, and Files version.
2. Resize the jump host and install the NKP CLI.
3. Upload the NKP node image to Prism Central without renaming it.
4. Reserve the six VLAN 154 addresses outside DHCP.
5. Create `nkp-mgmt` and apply the Pro license.
6. Create `nkp-ai-prod` with the platform worker size and the GPU pool.
7. Create the NFS storage class and enable the catalog applications.
8. Enable NAI and point its DNS name at the NAI MetalLB address.

## Capacity to request

Ask for this much capacity on the Prism Element cluster that will own the VMs. It does not include snapshots, image storage, or a second GPU node.

| | vCPU | Memory | Disk | GPU |
|---|---|---|---|---|
| Jump host growth | +2 | +8 GiB | +122 GiB | 0 |
| Management cluster | 44 | 176 GiB | 560 GiB | 0 |
| NAI cluster | 62 | 124 GiB | 780 GiB | 1 |
| **Total new** | **108** | **308 GiB** | **1.5 TiB** | **1** |
