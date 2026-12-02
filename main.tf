resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = "${var.project}-vpc"
  }
}

resource "aws_subnet" "main" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.253.0/24"
  availability_zone = "${var.region}a"
  tags = {
    Name = "${var.project}-private-subnet01"
  }
}


resource "aws_route_table" "main" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.project}-private-rtb01"
  }
}

resource "aws_route_table_association" "main" {
  subnet_id      = aws_subnet.main.id
  route_table_id = aws_route_table.main.id
}

resource "aws_iam_role" "frontend_session_manager" {
  name = "frontend-session-manager-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      },
    ]
  })

  tags = {
    Name = "frontend-session-manager-role"
  }
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.frontend_session_manager.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "frontend_session_manager" {
  name = "frontend-session-manager-role"
  role = aws_iam_role.frontend_session_manager.name
}

resource "aws_security_group" "frontend-vpc-endpoint-sg" {
  region      = var.region
  name        = "frontend-vpc-endpoint-sg"
  description = "Allow TLS inbound traffic and all outbound traffic"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "frontend-vpc-endpoint-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "allow_tls_ipv4" {
  security_group_id = aws_security_group.frontend-vpc-endpoint-sg.id
  cidr_ipv4         = aws_vpc.main.cidr_block
  from_port         = 443
  ip_protocol       = "tcp"
  to_port           = 443
}


resource "aws_security_group" "frontend-session-manager-sg" {
  name        = "frontend-session-manager-sg"
  region      = var.region
  description = "Deny inbound traffic and all tls traffic"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "frontend-session-manager-sg"
  }
}

resource "aws_vpc_security_group_egress_rule" "allow_all_traffic_ipv4" {
  security_group_id            = aws_security_group.frontend-session-manager-sg.id
  referenced_security_group_id = aws_security_group.frontend-vpc-endpoint-sg.id
  from_port                    = 443
  ip_protocol                  = "tcp"
  to_port                      = 443
  prefix_list_id               = data.aws_ec2_managed_prefix_list.perfix.id
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  vpc_endpoint_type = "Gateway"
  service_name      = "com.amazonaws.${var.region}.s3"
  route_table_ids   = [aws_route_table.main.id]
  tags = {
    Name = "${var.project}s3-gateway-endpoints"
  }
}


resource "aws_vpc_endpoint" "ssm" {
  vpc_id            = aws_vpc.main.id
  region            = var.region
  vpc_endpoint_type = "Interface"
  service_name      = "com.amazonaws.${var.region}.ssm"
  security_group_ids = [
    aws_security_group.frontend-vpc-endpoint-sg.id,
  ]
  subnet_ids = [
    aws_subnet.main.id
  ]
  private_dns_enabled = true
}

resource "aws_vpc_endpoint" "ssmmessages" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.ssmmessages"
  vpc_endpoint_type = "Interface"
  security_group_ids = [
    aws_security_group.frontend-vpc-endpoint-sg.id,
  ]
  subnet_ids = [
    aws_subnet.main.id
  ]
  private_dns_enabled = true
}

resource "aws_vpc_endpoint" "ec2messages" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.ec2messages"
  vpc_endpoint_type = "Interface"
  security_group_ids = [
    aws_security_group.frontend-vpc-endpoint-sg.id,
  ]
  subnet_ids = [
    aws_subnet.main.id
  ]
  private_dns_enabled = true
}

resource "aws_instance" "instance" {
  iam_instance_profile   = aws_iam_instance_profile.frontend_session_manager.name
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.main.id
  vpc_security_group_ids = [aws_security_group.frontend-session-manager-sg.id]
  tags = {
    Name = "${var.project}-instance"
  }
}
