# Values for this build. Override any of these on the CLI with -var 'key=value'.
profile           = "" # empty: use AWS_* env credentials (see build.sh)
owner             = "kmh"
aws_region        = "ap-southeast-2" # only region the org SCP allows EC2 in
aws_instance_type = "t3.micro"
arch              = "amd64"
