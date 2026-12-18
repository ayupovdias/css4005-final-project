# ADR-0007: CloudWatch for infrastructure and alerts, Prometheus and Grafana for the app

Status: accepted

## Context

I need dashboards for the load balancer, app RED metrics from `/metrics`, nodes, pods, HPA and MySQL, at least 4 alerts with email, and central logs with a request ID query.

## Decision

- CloudWatch: ALB metrics, EC2 CPU, CloudWatch agent memory and disk, custom MySQL metrics (replication lag, connections), one dashboard and 10 alarms. Alarms send ALARM and OK to an SNS email topic.
- Logs: Fluent Bit DaemonSet ships app pod logs and Traefik access logs to CloudWatch Logs. The CloudWatch agent ships MySQL error and slow logs and the boot logs. Saved Logs Insights queries follow one request ID.
- Request ID: the app uses `X-Request-ID` if present, otherwise the Root of the ALB `X-Amzn-Trace-Id`. So the same ID is in the ALB access log (S3), the Traefik log and the app log.
- In the cluster: Prometheus (2 days retention), kube-state-metrics and Grafana with a dashboard as code for Rate, Errors, Duration, pod CPU and memory, restarts and HPA replicas. Grafana is reached only through an SSM port forward.

## Alternatives considered

- Everything in CloudWatch (CloudWatch agent Prometheus scraping): one place, but histograms for latency are hard.
- Amazon Managed Prometheus and Grafana: good, but extra cost.

## Consequences

- Two tools to learn, but each one does the job it is best at.
- Prometheus data is lost when its pod restarts (emptyDir). That is fine for a short project. CloudWatch keeps the infrastructure history.
- Custom metrics and alarms cost about 6 USD per month if the platform runs all month.
