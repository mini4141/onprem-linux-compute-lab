output "nodes" {
  description = "Per node: instance id, private IP and the data volume device path"
  value = {
    for k, i in aws_instance.node : k => {
      instance_id = i.id
      private_ip  = i.private_ip
      data_device = "/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${replace(aws_ebs_volume.data[k].id, "-", "")}"
    }
  }
}

output "transfer_bucket" {
  value = aws_s3_bucket.transfer.bucket
}

output "vpc_cidr" {
  value = aws_vpc.lab.cidr_block
}
