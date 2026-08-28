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

variable "ssh_username" {
  description = "SSH username the provider uses to reach the node for cloud-init snippet upload. The Proxmox API has no snippet-upload endpoint, so the provider falls back to SSH for this; under API-token authentication ssh.username is mandatory (the token carries no OS user identity of its own)."
  type        = string
}

variable "ssh_agent" {
  description = "Use the local SSH agent for authentication to the node instead of a private key file."
  type        = bool
  default     = true
}
