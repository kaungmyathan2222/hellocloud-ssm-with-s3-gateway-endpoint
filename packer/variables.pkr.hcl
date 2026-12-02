variable "profile" {
  type        = string
  description = "AWS named profile. Leave empty to use AWS_* env credentials, which is required here: Packer cannot read this config's login_session key."
  default     = ""
}

variable "owner" {
  type        = string
  description = "Prefix for the AMI name, so you can find your own images."
  default     = "kmh"
}

variable "aws_region" {
  type        = string
  description = "Must match the region Terraform builds the VPC in: AMIs do not cross regions, and the S3 gateway endpoint only reaches same-region S3."
  default     = "ap-southeast-2"
}

variable "aws_instance_type" {
  type        = string
  description = "Throwaway build instance. Must match var.arch."
  default     = "t3.micro"
}

variable "arch" {
  type        = string
  description = "Ubuntu AMI architecture: amd64 or arm64. Keep in step with the agent .deb that user_data downloads (debian_amd64 / debian_arm64)."
  default     = "amd64"

  validation {
    condition     = contains(["amd64", "arm64"], var.arch)
    error_message = "The arch variable must be amd64 or arm64."
  }
}
