# ADR-0002: k3s with one server and an Auto Scaling group of agents

Status: accepted

## Context

My variant is `k3s-on-autoscaled-vms`. The app tier must run on Kubernetes across two zones, scale on two levels (pods and nodes) and sit behind the cloud load balancer. EKS costs 0.10 USD per hour for the control plane alone.

## Decision

- One k3s server (t3.small) in eu-central-1a with a fixed private IP (10.234.10.10). It is tainted `CriticalAddonsOnly=true:NoExecute`, so app pods never run on it.
- k3s agents come from a launch template and an Auto Scaling group over both app subnets (min 2, max 4). Target tracking keeps the average CPU of the group at 60 %, below the 80 % alarm.
- An agent joins at boot: it reads the join token from Secrets Manager and installs the exact k3s version that the server wrote to an SSM parameter. So an agent is never newer than the server.
- Ingress path: ALB (HTTPS) → target group on port 80 of the agents → k3s ServiceLB → Traefik (2 replicas, spread over zones) → app Service → pods.
- Pods: HorizontalPodAutoscaler at 70 % CPU (my variant), 2–6 replicas, topology spread on the zone label, PodDisruptionBudget min 1.
- A timer on the server deletes agent nodes that are NotReady for more than 10 minutes, so terminated VMs do not stay in the node list.

## Alternatives considered

- EKS: managed control plane, but too expensive for the budget.
- Three servers with embedded etcd (HA control plane): better, but three more VMs.
- AWS Load Balancer Controller: needs more IAM and does not work out of the box with k3s.

## Consequences

- The control plane is a single point of failure. If the server stops, existing pods keep serving traffic through the agents, but nothing can be rescheduled until it is back. I accept this for cost and document it.
- Node scaling reacts to CPU only. There is no cluster autoscaler, so pods that do not fit stay Pending until CPU grows. Requests are small, so 2 agents fit the normal load.
- Rebuilding a node is automatic (ASG), so node problems are fixed by replacing the VM, not by repairing it.
