# ADR-0003: Self-hosted MySQL with GTID replication and a scripted failover

Status: accepted

## Context

My variant uses MySQL, self-hosted on VMs (no RDS). RPO is 4 hours and RTO is 30 minutes. The budget is small.

## Decision

- Two t3.micro VMs: primary in eu-central-1a (10.234.20.10) and replica in eu-central-1b (10.234.21.10). Data is on a separate encrypted gp3 EBS volume mounted at `/var/lib/mysql`.
- Asynchronous replication with GTID auto-positioning over TLS (`REQUIRE SSL` for the `repl` user). The replica is `super_read_only`.
- Backups: EBS snapshots every 2 hours by Data Lifecycle Manager and `mysqldump` every hour to S3. Both are kept 30 days (variant retention).
- Failover is a script, not automatic: stop or lose the primary, run `mysql-promote` on the replica, then `platform-switch-db` on the k3s server. The app gets the new host through its ConfigMap and a rolling restart.
- A failback script turns the old primary into a replica and switches back.

## Alternatives considered

- Semi-synchronous replication: smaller data loss, but writes wait for the replica and a failed replica blocks the primary.
- Group Replication / InnoDB Cluster: automatic failover, but it needs three nodes and more memory.
- Automatic failover tools (Orchestrator, MHA): more moving parts than this project needs.

## Consequences

- Data loss on failover is only the replication lag (normally under 1 s), far below the 4 h RPO. Snapshots (2 h) and dumps (1 h) cover logical mistakes and disk loss.
- Failover needs a person to run the script. It takes a few minutes (measured in the drill), far below the 30 min RTO.
- I patch MySQL myself. Automatic upgrades skip `mysql-*` packages so the database does not restart by surprise.
