prefix              = "flashticket"
aws_region          = "eu-west-3"
localstack_endpoint = "http://localhost:4566"
aws_access_key      = "test"
aws_secret_key      = "test"

tags = {
  Project = "flashticket"
  Env     = "dev"
}

# Zips construits depuis le dépôt du jour 2 (dossier functions/ de ce dépôt) :
#   (cd functions/create-order && npm ci && npm run package)
#   (cd functions/process-order && zip -q -j ../process-order.zip handler.py)
create_order_zip_path  = "../../../functions/create-order/create-order.zip"
process_order_zip_path = "../../../functions/process-order.zip"
