provider "aws" {
  region = "us-east-1"
}

# Crear security group EC2
resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-ec2"
  description = "Security group para el servicio EFS"
  vpc_id      = "vpc-0b4e3ec247ede4cc9"
}


# Crear el security group ELB
resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb"
  description = "Security group para el servicio EFS"
  vpc_id      = "vpc-0b4e3ec247ede4cc9"
}