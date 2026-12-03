variable "aws_profile" {
  description = "AWS CLI profile to deploy with."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "owner" {
  description = "Value of the owner tag on every resource."
  type        = string
}

variable "expiry" {
  description = "Value of the expiry tag (YYYY-MM-DD). Accounts with a reaper delete resources past it."
  type        = string

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.expiry))
    error_message = "expiry must be YYYY-MM-DD."
  }
}

variable "name" {
  description = "Name of the instance, its IAM role, and its ssh host alias."
  type        = string
  default     = "dotfiles-dev"
}

variable "instance_type" {
  description = "EC2 instance type. Must match architecture."
  type        = string
  default     = "m8g.xlarge"
}

variable "architecture" {
  description = "Ubuntu AMI architecture: arm64 or amd64."
  type        = string
  default     = "arm64"
}

variable "root_volume_size" {
  description = "Root volume size in GiB. The full mise tool set takes about 17GiB."
  type        = number
  default     = 100
}

variable "ssh_public_key_path" {
  description = "Public key installed for the ubuntu user."
  type        = string
  default     = null
}

variable "dotfiles_from" {
  description = "Repository user-data bootstraps from with `mise bootstrap --from`. Empty skips it, leaving bootstrap to `mise run ec2:bootstrap`."
  type        = string
  default     = ""
}

variable "idle_stop_minutes" {
  description = "Stop the instance after this many minutes with average CPU below idle_cpu_percent. 0 disables."
  type        = number
  default     = 120
}

variable "idle_cpu_percent" {
  description = "CPU utilization below which the instance counts as idle."
  type        = number
  default     = 2
}
