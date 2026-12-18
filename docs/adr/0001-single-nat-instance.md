# ADR-0001: One NAT instance for both zones

Status: accepted

## Context

The app and db subnets are private. The VMs still need outbound internet: Ubuntu packages, the k3s binary, container images, and AWS APIs (Secrets Manager, SSM, CloudWatch, ECR). My monthly budget is 40 USD. In Frankfurt one NAT Gateway costs about 0.052 USD per hour (about 38 USD per month) plus 0.052 USD per GB. Two NAT Gateways (one per zone) would cost more than the whole budget.

## Decision

I use one small NAT instance (t3.nano, Ubuntu, iptables masquerade, source/destination check off) in the public subnet of eu-central-1a. Both private route tables (app and db) send 0.0.0.0/0 to it. S3 traffic uses a free S3 gateway endpoint, so backups and attachments do not pass through the NAT. The module also supports `nat_mode = "gateway"` (one managed NAT Gateway) with one variable change.

## Alternatives considered

- Two NAT Gateways, one per zone: best availability, but about 76 USD per month.
- One NAT Gateway: managed and simple, about 38 USD per month, still too close to the cap.
- No NAT, VMs in public subnets: cheapest, but it breaks the 3-tier design and gives every VM a public IP.
- VPC interface endpoints for each AWS service: about 7–8 USD per endpoint per month, and they do not cover GitHub, Docker Hub or Ubuntu mirrors.

## Consequences

- Cost is about 4.4 USD per month for the instance plus 3.65 USD for its public IPv4.
- The NAT instance is a single point of failure for outbound traffic. If it fails, running pods and MySQL keep serving users (inbound traffic does not use the NAT), but package installs, image pulls and AWS API calls stop until it is back. EC2 automatic recovery restarts it on a host failure.
- I must patch this VM myself (unattended-upgrades is on).
- The security group of the NAT only accepts 80/443 from the VPC CIDR.
