locals {
  bucket_arn       = "arn:aws:s3:::${var.bucket_name}"
  log_groups_arn   = "arn:aws:logs:${var.region}:${var.account_id}:log-group:/${var.prefix}/*"
  param_arn_prefix = "arn:aws:ssm:${var.region}:${var.account_id}:parameter/${var.prefix}"
  ssm_core_arn     = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  ec2_roles        = toset(["k3s-server", "k3s-agent", "mysql", "nat"])
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2" {
  for_each           = local.ec2_roles
  name               = "${var.prefix}-${each.key}"
  description        = "Instance role of the ${each.key} VMs"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  for_each   = local.ec2_roles
  role       = aws_iam_role.ec2[each.key].name
  policy_arn = local.ssm_core_arn
}

resource "aws_iam_instance_profile" "ec2" {
  for_each = local.ec2_roles
  name     = "${var.prefix}-${each.key}"
  role     = aws_iam_role.ec2[each.key].name
}

data "aws_iam_policy_document" "observability" {
  statement {
    sid       = "ShipLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = [local.log_groups_arn]
  }

  statement {
    sid       = "PublishMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = ["CWAgent", var.metrics_namespace]
    }
  }

  statement {
    sid       = "CloudWatchAgentTags"
    actions   = ["ec2:DescribeTags"]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "attachments" {
  statement {
    sid       = "AttachmentObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.bucket_arn}/attachments/*"]
  }

  statement {
    sid       = "AttachmentPrefixList"
    actions   = ["s3:ListBucket"]
    resources = [local.bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["attachments/", "attachments/*"]
    }
  }
}

data "aws_iam_policy_document" "k3s_server" {
  source_policy_documents = [
    data.aws_iam_policy_document.observability.json,
    data.aws_iam_policy_document.attachments.json,
  ]

  statement {
    sid     = "ReadPlatformSecrets"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      var.secret_arns["k3s_token"],
      var.secret_arns["secret_key"],
      var.secret_arns["app_rw"],
      var.secret_arns["app_ro"],
      var.secret_arns["grafana"],
    ]
  }

  statement {
    sid       = "EcrToken"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid       = "PullAppImage"
    actions   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages"]
    resources = [var.ecr_repository_arn]
  }

  statement {
    sid       = "ReadManifests"
    actions   = ["s3:GetObject"]
    resources = ["${local.bucket_arn}/k8s/*"]
  }

  statement {
    sid       = "ListManifests"
    actions   = ["s3:ListBucket"]
    resources = [local.bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["k8s/*"]
    }
  }

  statement {
    sid       = "PlatformParameters"
    actions   = ["ssm:GetParameter", "ssm:PutParameter"]
    resources = ["${local.param_arn_prefix}/app/*", "${local.param_arn_prefix}/k3s/*"]
  }
}

data "aws_iam_policy_document" "k3s_agent" {
  source_policy_documents = [
    data.aws_iam_policy_document.observability.json,
    data.aws_iam_policy_document.attachments.json,
  ]

  statement {
    sid       = "ReadJoinToken"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.secret_arns["k3s_token"]]
  }

  statement {
    sid       = "ReadServerVersion"
    actions   = ["ssm:GetParameter"]
    resources = ["${local.param_arn_prefix}/k3s/*"]
  }
}

data "aws_iam_policy_document" "mysql" {
  source_policy_documents = [data.aws_iam_policy_document.observability.json]

  statement {
    sid     = "ReadDatabaseSecrets"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      var.secret_arns["admin"],
      var.secret_arns["app_rw"],
      var.secret_arns["app_ro"],
      var.secret_arns["repl"],
    ]
  }

  statement {
    sid       = "BackupObjects"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${local.bucket_arn}/backups/*"]
  }

  statement {
    sid       = "BackupPrefixList"
    actions   = ["s3:ListBucket"]
    resources = [local.bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["backups/", "backups/*"]
    }
  }
}

resource "aws_iam_role_policy" "k3s_server" {
  name   = "platform"
  role   = aws_iam_role.ec2["k3s-server"].id
  policy = data.aws_iam_policy_document.k3s_server.json
}

resource "aws_iam_role_policy" "k3s_agent" {
  name   = "platform"
  role   = aws_iam_role.ec2["k3s-agent"].id
  policy = data.aws_iam_policy_document.k3s_agent.json
}

resource "aws_iam_role_policy" "mysql" {
  name   = "platform"
  role   = aws_iam_role.ec2["mysql"].id
  policy = data.aws_iam_policy_document.mysql.json
}

data "aws_iam_policy_document" "dlm_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dlm" {
  name               = "${var.prefix}-dlm"
  description        = "Data Lifecycle Manager role for MySQL data volume snapshots"
  assume_role_policy = data.aws_iam_policy_document.dlm_assume.json
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}
