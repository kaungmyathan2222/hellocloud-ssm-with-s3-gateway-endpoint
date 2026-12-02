packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = "~> 1.3"
    }
  }
}

locals {
  # {{timestamp}} is legacy JSON-template syntax and does not interpolate in
  # HCL2; AMI names also reject { and }, so build it with HCL functions.
  timestamp = regex_replace(timestamp(), "[- TZ:]", "")
}

source "amazon-ebs" "no-ssm-agent" {
  profile       = var.profile
  region        = var.aws_region
  instance_type = var.aws_instance_type

  ami_name     = "${var.owner}-ubuntu-no-ssm-agent-${local.timestamp}"
  ssh_username = "ubuntu"

  # Never hardcode an AMI id: they are region-specific and go stale.
  source_ami_filter {
    filters = {
      name                = "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-${var.arch}-server-*"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }
    owners      = ["099720109477"] # Canonical
    most_recent = true
  }

  # Leaving ami_groups unset keeps the AMI private to this account.

  tags = {
    Name    = "${var.owner}-ubuntu-no-ssm-agent"
    BuiltBy = "packer"
    Purpose = "ssm-agent-removed"
    Arch    = var.arch
  }
}

build {
  name    = "ubuntu-no-ssm-agent"
  sources = ["source.amazon-ebs.no-ssm-agent"]

  # Ubuntu 24.04 ships the SSM agent preinstalled as a snap. Removing it is the
  # entire point of this image: it manufactures the bootstrap problem that the
  # S3 gateway endpoint exists to solve. With the agent already present, the
  # scenario appears to work whether or not S3 is reachable.
  provisioner "shell" {
    inline = [
      "set -eux",
      # cloud-init still holds the apt/dpkg/snapd locks at first boot; waiting
      # is deterministic where a fixed sleep is not.
      "cloud-init status --wait",
      # Tolerate absence: Canonical has changed whether this ships by default.
      # The verification step below is what actually enforces the outcome.
      "sudo snap remove amazon-ssm-agent || true",
    ]
  }

  # The instance that boots from this AMI has no internet, so anything the
  # user_data script needs must already be in the image. Installed here, while
  # the build instance still has a route out.
  provisioner "shell" {
    inline = [
      "set -eux",
      "export DEBIAN_FRONTEND=noninteractive",
      "sudo apt-get update -qq",
      # wget fetches the agent .deb from S3; ca-certificates lets it verify the
      # https endpoint. Explicit rather than assumed present.
      "sudo apt-get install -y -qq wget ca-certificates",
    ]
  }

  # Fail the build here rather than discovering it on every instance launched
  # from a broken AMI. Without this, a silently-failed removal ships an image
  # that still has the agent, scenario 3 connects, and the S3 path is never
  # actually exercised — the most misleading possible outcome.
  provisioner "shell" {
    inline = [
      "set -eux",
      "if snap list amazon-ssm-agent >/dev/null 2>&1; then echo 'FAIL: agent snap still installed'; snap list; exit 1; fi",
      "if command -v amazon-ssm-agent >/dev/null 2>&1; then echo 'FAIL: agent binary still on PATH'; exit 1; fi",
      "if systemctl list-unit-files 2>/dev/null | grep -q amazon-ssm-agent; then echo 'FAIL: agent unit still present'; exit 1; fi",
      "wget --version | head -1",
      "echo 'verified: no SSM agent, wget present'",
    ]
  }

  # Writes the AMI id to disk so Terraform (or you) can read it without
  # scraping the build log.
  post-processor "manifest" {
    output     = "manifest.json"
    strip_path = true
  }
}
