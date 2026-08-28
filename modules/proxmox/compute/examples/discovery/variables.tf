variable "endpoint" {
  description = "Proxmox VE API endpoint, for example https://pve-01.example.com:8006/"
  type        = string
}

variable "api_token" {
  description = "Proxmox API token in the form user@realm!tokenid=uuid."
  type        = string
  sensitive   = true
}

variable "insecure" {
  description = "Skip TLS verification. Set true for self-signed cluster certificates."
  type        = bool
  default     = false
}
