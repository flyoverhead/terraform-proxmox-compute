variable "endpoint" {
  description = "Proxmox VE API endpoint."
  type        = string
}

variable "api_token" {
  description = "Proxmox API token in the form user@realm!tokenid=uuid."
  type        = string
  sensitive   = true
}

variable "insecure" {
  description = "Skip TLS verification."
  type        = bool
  default     = false
}
