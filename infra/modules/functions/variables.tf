variable "prefix" {
  description = "Préfixe des noms de ressources"
  type        = string
}

# ---------- Entrées venant du module messaging ----------
variable "orders_queue_arn" {
  description = "ARN de la file des commandes (sortie de messaging)"
  type        = string
}

variable "orders_queue_url" {
  description = "URL de la file des commandes (sortie de messaging)"
  type        = string
}

variable "orders_table_arn" {
  description = "ARN de la table des commandes (sortie de messaging)"
  type        = string
}

# ---------- create-order ----------
variable "create_order_runtime" {
  type    = string
  default = "nodejs20.x"
}

variable "create_order_handler" {
  type    = string
  default = "index.handler"
}

variable "create_order_zip_path" {
  description = "Zip produit par `npm ci && npm run package` dans functions/create-order"
  type        = string
}

variable "create_order_memory_size" {
  description = "Mémoire allouée à create-order (Mo), sélectionnée à partir des mesures du TD4"
  type        = number
  default     = 512
}

variable "create_order_url_auth_type" {
  description = "Authentification de l'URL de fonction (NONE ou AWS_IAM)"
  type        = string
  default     = "NONE"
}

# ---------- process-order ----------
variable "process_order_runtime" {
  type    = string
  default = "python3.12"
}

variable "process_order_handler" {
  type    = string
  default = "handler.handler"
}

variable "process_order_zip_path" {
  description = "Zip contenant functions/process-order/handler.py"
  type        = string
}

variable "process_order_memory_size" {
  description = "Mémoire allouée à process-order (Mo), sélectionnée à partir des mesures du TD4"
  type        = number
  default     = 512
}

# ---------- Commun ----------
variable "lambda_timeout" {
  description = "Timeout des fonctions (s)"
  type        = number
  default     = 10
}

variable "log_retention_days" {
  description = "Rétention CloudWatch des journaux des fonctions (jours)"
  type        = number
  default     = 7
}

variable "batch_size" {
  description = "Taille des lots SQS -> process-order"
  type        = number
  default     = 10
}

variable "require_secure_transport" {
  description = "Ajoute la condition aws:SecureTransport aux politiques IAM (jour 1)"
  type        = bool
  default     = true
}

variable "orders_table_name" {
  description = "Nom de la table des commandes (TABLE_ORDERS de process-order)"
  type        = string
}

variable "idempotency_table_name" {
  description = "Nom de la table d'idempotence (TABLE_IDEMPOTENCY de process-order)"
  type        = string
}

variable "idempotency_table_arn" {
  description = "ARN de la table d'idempotence"
  type        = string
}

variable "sales_stream_name" {
  description = "Nom du flux des ventes (STREAM_NAME de process-order)"
  type        = string
}

variable "sales_stream_arn" {
  description = "ARN du flux des ventes"
  type        = string
}
