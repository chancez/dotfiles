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

variable "extra_tags" {
  description = "Tags added to every resource, e.g. ones an organization policy requires at launch."
  type        = map(string)
  default     = {}
}

variable "access" {
  description = <<-EOT
    How ssh reaches the instance, with no port open to the internet either way:
    "ssm" tunnels through Session Manager and needs an instance profile (create_instance_role or
    instance_profile); "eice" tunnels through an EC2 Instance Connect Endpoint and needs none.
  EOT
  type        = string
  default     = "ssm"

  validation {
    condition     = contains(["ssm", "eice"], var.access)
    error_message = "access must be ssm or eice."
  }
}

variable "create_instance_role" {
  description = "Create an IAM role and instance profile with AmazonSSMManagedInstanceCore. Needs iam:CreateRole; otherwise set instance_profile."
  type        = bool
  default     = false
}

variable "instance_profile" {
  description = "Existing instance profile to attach, used when create_instance_role is false."
  type        = string
  default     = null
}

variable "name" {
  description = "Name of the instance, its hostname, its IAM role, and its ssh host alias."
  type        = string
  default     = "dotfiles-dev"
}

variable "user" {
  description = "Login user, created on first boot with passwordless sudo unless it is the AMI's ubuntu."
  type        = string
  default     = "ubuntu"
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

variable "root_volume_iops" {
  description = "Root volume IOPS, 3000 to 16000. Above gp3's baseline of 3000 costs extra."
  type        = number
  default     = 3000
}

variable "root_volume_throughput" {
  description = "Root volume throughput in MiB/s, 125 to 1000, at most a quarter of root_volume_iops. Above gp3's baseline of 125 costs extra."
  type        = number
  default     = 125
}

variable "ssh_public_key_path" {
  description = "Public key installed for the login user."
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
