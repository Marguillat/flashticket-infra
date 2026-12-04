# Rôles IAM du jour 1 (iam/create-order.json, iam/process-order.json),
# un rôle par fonction au lieu du "lambda-role" partagé de bootstrap.sh.

locals {
  secure_transport_condition = var.require_secure_transport ? [{
    test     = "Bool"
    variable = "aws:SecureTransport"
    values   = ["true"]
  }] : []
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# ---------- create-order ----------
data "aws_iam_policy_document" "create_order" {
  statement {
    sid       = "PublierCommandesDansLaFile"
    actions   = ["sqs:SendMessage", "sqs:GetQueueUrl"]
    resources = [var.orders_queue_arn]

    dynamic "condition" {
      for_each = local.secure_transport_condition
      content {
        test     = condition.value.test
        variable = condition.value.variable
        values   = condition.value.values
      }
    }
  }
}

resource "aws_iam_role" "create_order" {
  name               = "${var.prefix}-create-order-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy" "create_order" {
  name   = "${var.prefix}-create-order"
  role   = aws_iam_role.create_order.id
  policy = data.aws_iam_policy_document.create_order.json
}

# ---------- process-order ----------
data "aws_iam_policy_document" "process_order" {
  statement {
    sid = "ConsommerLaFileDesCommandes"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
      "sqs:GetQueueUrl",
    ]
    resources = [var.orders_queue_arn]

    dynamic "condition" {
      for_each = local.secure_transport_condition
      content {
        test     = condition.value.test
        variable = condition.value.variable
        values   = condition.value.values
      }
    }
  }

  statement {
    sid       = "EcrireLesCommandesDansLaTable"
    actions   = ["dynamodb:PutItem"]
    resources = [var.orders_table_arn]

    dynamic "condition" {
      for_each = local.secure_transport_condition
      content {
        test     = condition.value.test
        variable = condition.value.variable
        values   = condition.value.values
      }
    }
  }

  # Ajout jour 2 : handler.py verrouille la clé d'idempotence puis la passe à DONE.
  statement {
    sid       = "GererLIdempotence"
    actions   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
    resources = [var.idempotency_table_arn]

    dynamic "condition" {
      for_each = local.secure_transport_condition
      content {
        test     = condition.value.test
        variable = condition.value.variable
        values   = condition.value.values
      }
    }
  }

  # Ajout jour 2 : handler.py publie OrderConfirmed dans le flux des ventes.
  statement {
    sid       = "PublierLesVentes"
    actions   = ["kinesis:PutRecord"]
    resources = [var.sales_stream_arn]

    dynamic "condition" {
      for_each = local.secure_transport_condition
      content {
        test     = condition.value.test
        variable = condition.value.variable
        values   = condition.value.values
      }
    }
  }
}

resource "aws_iam_role" "process_order" {
  name               = "${var.prefix}-process-order-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy" "process_order" {
  name   = "${var.prefix}-process-order"
  role   = aws_iam_role.process_order.id
  policy = data.aws_iam_policy_document.process_order.json
}
