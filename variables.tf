variable "region" {
  type    = string
  default = "ap-southeast-2"
}


variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "project" {
  type    = string
  default = "frontend"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}
