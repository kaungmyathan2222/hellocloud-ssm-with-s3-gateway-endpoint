data "aws_ami" "ubuntu" {
  most_recent = true
  state       = "available"
  owners      = ["self"]

  filter {
    name   = "name"
    values = ["kmh-ubuntu-no-ssm-agent-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ec2_managed_prefix_list" "perfix" {
  name = "com.amazonaws.${var.region}.s3"
}
