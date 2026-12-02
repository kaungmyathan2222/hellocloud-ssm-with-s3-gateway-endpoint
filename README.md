# SSM Session Manager with an S3 gateway endpoint

A root shell on an EC2 instance whose AMI has **no SSM agent at all**. No internet,
no SSH key, no public IP, no inbound rules. The agent is downloaded from S3 at first
boot through a gateway endpoint, then dials out over PrivateLink.

`ap-southeast-2` · 17 resources · ~$1/day while running (the gateway endpoint is free).

![architecture](docs/architecture.png)

Source: [`docs/architecture.excalidraw`](docs/architecture.excalidraw) — re-export to PNG after editing.

## Why S3 is involved at all

Scenarios 1 and 2 worked on the first try because Ubuntu ships the SSM agent
preinstalled as a snap. Packer strips it here:

```
sudo snap remove amazon-ssm-agent
```

That manufactures the bootstrap problem: an instance with no agent and no internet.
AWS publishes the agent in a regional S3 bucket, so the instance needs a way to reach
S3 without leaving the VPC. **The three interface endpoints still carry the session —
S3 only delivers the binary.**

## Run it

```bash
cd packer && ./build.sh          # ~7 min, writes the AMI id to manifest.json
cd .. && terraform init && terraform apply
```

The build verifies the agent is really gone and fails if it isn't — a silently-failed
removal would ship an image that connects whether or not S3 works, which is the most
misleading possible outcome.

```bash
aws ssm describe-instance-information --region ap-southeast-2 --output table
$(terraform output -raw start_session)
```

Allow longer than scenario 1: the agent has to download and install before it can
start registering.

## Prove it

```bash
sudo cat /var/log/user-data.log
```

```
no internet, as designed
+ wget -q -O /tmp/amazon-ssm-agent.deb https://s3.ap-southeast-2.amazonaws.com/...
+ break
Setting up amazon-ssm-agent (3.3.5828.0-1) ...
agent installed from S3 with no internet access
```

The agent arrived as a **.deb**, not a snap:

```bash
dpkg -l amazon-ssm-agent | tail -1     # ii  amazon-ssm-agent 3.3.5828.0-1
snap list | grep ssm                   # nothing — Packer's removal held
ping -c2 8.8.8.8                       # 100% packet loss
```

### The two mechanisms, side by side

```bash
getent hosts ssm.ap-southeast-2.amazonaws.com    # 10.0.253.103     ← private
getent hosts s3.ap-southeast-2.amazonaws.com     # 3.5.165.212 …    ← public
```

Same VPC, same moment, two unrelated tricks. The **interface** endpoint rewrites DNS
so the hostname resolves to an ENI in your subnet. The **gateway** endpoint doesn't
touch DNS at all — S3 keeps its public address and the route table quietly keeps the
packets inside AWS.

```bash
sudo grep "opened websocket" /var/log/amazon/ssm/amazon-ssm-agent.log
```

`10.0.253.x:443` — your shell rides PrivateLink. S3's job ended at boot.

```bash
terraform destroy
```

`destroy` does **not** remove the Packer AMI or its EBS snapshot. Delete those by hand.

## Gotchas

- **`user_data` runs exactly once.** If the download fails there is no retry, no agent, and no session — so no way to read the log that would tell you why. Unlike scenario 1's `TargetNotConnected`, this race does not self-heal. Hence `depends_on = [aws_vpc_endpoint.s3]` plus a retry loop.
- **A gateway endpoint takes `route_table_ids`**, not `subnet_ids` or `security_group_ids`. No ENI exists, so there is no security group to attach and `private_dns_enabled` is meaningless.
- **Two egress rules, not one.** The session goes to the endpoint SG; S3 goes to a public range. One AWS rule has exactly one destination. Using `0.0.0.0/0` for the S3 rule would make the first rule dead while still reading like least privilege — use `aws_ec2_managed_prefix_list` instead.
- **Interpolate the region in the wget URL.** Gateway endpoints are same-region only. Another region's hostname misses the prefix list, misses the route, tries the internet, and hangs.
- **Keep Packer's `arch` in step with the `.deb` path** (`debian_amd64`).
- **`most_recent = true` + `owners = ["self"]`** means the next `packer build` replaces the instance on the next apply.

## Files

`main.tf` VPC, subnet, route table, IAM, 2 SGs, 3 interface endpoints, S3 gateway endpoint, 1 instance with `user_data` ·
`data.tf` own AMI + S3 managed prefix list · `variables.tf` · `outputs.tf` ·
`packer/` AMI with the agent stripped

## Related

- `../ssm-with-vpcendpoint` — PrivateLink only, agent preinstalled
- `../ssm-without-vpcendpoint` — NAT gateway, real internet

Based on the `hellocloud.io` Session Manager lab.
