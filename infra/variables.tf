variable "project" {
  type    = string
  default = "onprem-linux-compute-lab"
}

variable "region" {
  type    = string
  default = "ap-southeast-2"
}

variable "profile" {
  type    = string
  default = "deployer"
}

variable "instance_type" {
  description = "Size of the four machines"
  type        = string
  default     = "t3.small"
}

variable "vpc_cidr" {
  type    = string
  default = "10.90.0.0/16"
}

variable "data_volume_gb" {
  description = "Size of the extra EBS gp3 volume per node (formatted XFS by Ansible)"
  type        = number
  default     = 4
}
