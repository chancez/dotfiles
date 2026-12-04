locals {
  ssh_public_key   = trimspace(file(coalesce(var.ssh_public_key_path, "${path.module}/../../ssh/.ssh/personal.pub")))
  subnet_id        = sort(data.aws_subnets.default.ids)[0]
  instance_profile = var.create_instance_role ? aws_iam_instance_profile.this[0].name : var.instance_profile
  # volume_tags replaces the provider's default tags on volumes instead of merging with them.
  tags = merge(var.extra_tags, { Name = var.name, owner = var.owner, expiry = var.expiry })
}

data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/${var.architecture}/hvm/ebs-gp3/ami-id"
}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# No ingress from the internet: ssh arrives through SSM (no rule needed) or, with access = eice,
# only from the Instance Connect Endpoint's security group.
resource "aws_security_group" "this" {
  name        = var.name
  description = "${var.name}: egress only, access through SSM"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = var.name
  }
}

resource "aws_vpc_security_group_ingress_rule" "ssh_from_eice" {
  count = var.access == "eice" ? 1 : 0

  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = aws_security_group.eice[0].id
  ip_protocol                  = "tcp"
  from_port                    = 22
  to_port                      = 22
}

resource "aws_security_group" "eice" {
  count = var.access == "eice" ? 1 : 0

  name        = "${var.name}-eice"
  description = "${var.name}: Instance Connect Endpoint, ssh to the instance only"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.this.id]
  }

  tags = {
    Name = "${var.name}-eice"
  }
}

resource "aws_ec2_instance_connect_endpoint" "this" {
  count = var.access == "eice" ? 1 : 0

  subnet_id          = local.subnet_id
  security_group_ids = [aws_security_group.eice[0].id]

  tags = {
    Name = var.name
  }
}

resource "aws_iam_role" "this" {
  count = var.create_instance_role ? 1 : 0

  name = var.name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  count = var.create_instance_role ? 1 : 0

  role       = aws_iam_role.this[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  count = var.create_instance_role ? 1 : 0

  name = var.name
  role = aws_iam_role.this[0].name
}

resource "aws_instance" "this" {
  lifecycle {
    precondition {
      condition     = var.access != "ssm" || local.instance_profile != null
      error_message = "access = ssm needs an instance profile: set create_instance_role or instance_profile, or use access = eice."
    }
    # A new Ubuntu AMI or an edited user-data script would otherwise replace the instance and
    # its disk. Rebuild deliberately with `terraform apply -replace=aws_instance.this`.
    ignore_changes = [ami, user_data]
  }

  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.instance_type
  subnet_id              = local.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = local.instance_profile

  # The default VPC has no NAT gateway, so outbound access needs a public address. Nothing is
  # reachable on it: the security group allows no ingress.
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    ssh_public_key = local.ssh_public_key
    dotfiles_from  = var.dotfiles_from
    user           = var.user
    hostname       = var.name
  })

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    iops        = var.root_volume_iops
    throughput  = var.root_volume_throughput
    encrypted   = true
  }

  tags = {
    Name = var.name
  }

  volume_tags = local.tags
}

resource "aws_cloudwatch_metric_alarm" "idle_stop" {
  count = var.idle_stop_minutes > 0 ? 1 : 0

  alarm_name          = "${var.name}-idle-stop"
  alarm_description   = "Stop ${var.name} after ${var.idle_stop_minutes} minutes below ${var.idle_cpu_percent}% CPU."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.this.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = ceil(var.idle_stop_minutes / 5)
  comparison_operator = "LessThanThreshold"
  threshold           = var.idle_cpu_percent
  # A stopped instance reports nothing; that must not count as idle or busy.
  treat_missing_data = "notBreaching"
  alarm_actions      = ["arn:aws:automate:${var.region}:ec2:stop"]
}
