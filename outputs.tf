output "start_session" {
  value = "aws ssm start-session --target ${aws_instance.instance.id} --region ${var.region}"
}
