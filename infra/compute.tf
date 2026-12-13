# Four t3.small machines stand in for bare metal. Ubuntu 24.04, IMDSv2 only,
# encrypted gp3 root disk plus one gp3 data volume each (XFS, set up by Ansible).
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

locals {
  nodes = {
    node1 = "controller: slurmctld, Jenkins, MinIO"
    node2 = "compute: slurmd, k3s server, MinIO"
    node3 = "compute: slurmd, Jenkins agent, k3s agent, MinIO"
    node4 = "agent: Jenkins agent, k3s agent, MinIO, monitoring"
  }
}

resource "aws_instance" "node" {
  for_each               = local.nodes
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.lab.id
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = aws_iam_instance_profile.node.name
  user_data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
    hostname = each.key
  })

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  tags = { Name = "${var.project}-${each.key}", Role = each.value }
}

resource "aws_ebs_volume" "data" {
  for_each          = local.nodes
  availability_zone = aws_subnet.lab.availability_zone
  size              = var.data_volume_gb
  type              = "gp3"
  encrypted         = true
  tags              = { Name = "${var.project}-${each.key}-data" }
}

resource "aws_volume_attachment" "data" {
  for_each    = local.nodes
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.data[each.key].id
  instance_id = aws_instance.node[each.key].id
}
