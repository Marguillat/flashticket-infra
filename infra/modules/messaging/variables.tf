variable "prefix" {
  description = "Préfixe des noms de ressources"
  type        = string
}

variable "visibility_timeout" {
  description = "Délai de visibilité de la file (s), supérieur au timeout de process-order"
  type        = number
  default     = 60
}

variable "max_receive_count" {
  description = "Nombre de réceptions avant envoi en DLQ"
  type        = number
  default     = 3
}

variable "billing_mode" {
  description = "Mode de facturation des tables DynamoDB"
  type        = string
  default     = "PAY_PER_REQUEST"
}

variable "orders_hash_key" {
  description = "Clé de partition de la table des commandes"
  type        = string
  default     = "orderId"
}

variable "idempotency_hash_key" {
  description = "Clé de partition de la table d'idempotence"
  type        = string
  default     = "pk"
}

variable "idempotency_ttl_attribute" {
  description = "Attribut TTL de la table d'idempotence"
  type        = string
  default     = "ttl"
}

variable "sales_shard_count" {
  description = "Nombre de shards du flux des ventes"
  type        = number
  default     = 1
}
