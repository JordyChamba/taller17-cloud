provider "aws" {
  region = "us-east-1"
}

data "aws_subnets" "vpc_subnets" {
  filter {
    name   = "vpc-id"
    values = ["vpc-0b4e3ec247ede4cc9"]
  }
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-ec2"
  description = "security group para mi instancia terraform"
  vpc_id      = "vpc-0b4e3ec247ede4cc9"
}

resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb"
  description = "security group para mi load balancer de terraform"
  vpc_id      = "vpc-0b4e3ec247ede4cc9"
}

# --- Reglas de ENTRADA - SG ELB ---
resource "aws_vpc_security_group_ingress_rule" "entrada_http_elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# --- Reglas de SALIDA - SG ELB ---
resource "aws_vpc_security_group_egress_rule" "salida_elb_a_ec2" {
  security_group_id            = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
}

# --- Reglas de ENTRADA - SG EC2 ---
resource "aws_vpc_security_group_ingress_rule" "entrada_http_desde_elb" {
  security_group_id            = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
}

# --- Reglas de SALIDA - SG EC2 ---
resource "aws_vpc_security_group_egress_rule" "salida_internet_ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

//Crear el ALB
resource "aws_lb" "mi-alb" {
  name               = "mi-alb-terraform"
  //false es un balanceador publico, true es un balanceador interno
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets = [
    "subnet-0093019b13f149188",
    "subnet-0e328935b6f3f51d7",
    "subnet-0a01f1d0884d60c66",
    "subnet-0dd3c5d643c86c003",
    "subnet-0915d2cfc150191be",
    "subnet-0e8c3f4d043fd13da",
  ]
  tags = {
    Name = "mi-alb-balanceador"
  }
}

//crear el target group
resource "aws_lb_target_group" "mi-target-group" {
  name                          = "mi-target-group-terraform"
  port                          = 80 //protocolo con el que se comunicara con las instancias
  protocol                      = "HTTP"
  protocol_version              = "HTTP1"
  target_type                   = "instance" //tipo de target, puede ser instance, ip o lambda
  //VPC donde se encuentran las instancias EC2
  vpc_id                        = "vpc-0b4e3ec247ede4cc9"
  load_balancing_algorithm_type = "round_robin" //algoritmo de balanceo de carga
  //health_check
  health_check {
    //habilitar health check
    enabled             = true
    //protocolo de health check
    protocol            = "HTTP"
    port                = 80
    path                = "/"
    interval            = 30
    timeout             = 5 //tiempo
    healthy_threshold   = 3
    unhealthy_threshold = 3
    matcher             = "200"
  }

  tags = {
    Name = "mi-target-group-terraform"
  }
}

resource "aws_instance" "instancias_elb" {
  count                  = 3
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t3.micro"
  key_name               = "mi-primera-llaves-jc"
  vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]
  user_data              = <<-EOT
    #!/bin/bash
    dnf update -y
    dnf install -y httpd
    systemctl enable --now httpd

    # Declarar las variables
    IP=$(hostname -I)
    USUARIO=$(whoami)
    HOSTNAME=$(hostname)
    FECHA=$(date)

    # Pagina HTML (quitamos las comillas simples de EOF)
    cat > /var/www/html/index.html <<EOF
    <!DOCTYPE html>
    <html lang="es">
    <head>
    <meta charset="UTF-8">
    <title>Mi primera instancia EC2</title>
    </head>
    <body>
    <h1>Bienvenidos a AWS</h1>
    <h1>IP: $IP</h1>
    <h1>Usuario: $USUARIO</h1>
    <h1>Hostname: $HOSTNAME</h1>
    <h1>Fecha: $FECHA</h1>
    </body>
    </html>
    EOF
  EOT

  tags = {
    Name = "instancia-elb-${count.index + 1}"
  }
}

//asociar las instancias al target group
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
  count            = 3
  //Identificador ARN del traget group
  target_group_arn = aws_lb_target_group.mi-target-group.arn

  //identifiador de la instancia EC2
  target_id        = aws_instance.instancias_elb[count.index].id

  //puerto donde estan escuchando las instancias
  port             = 80
}

//creacion de listener de ALB
resource "aws_lb_listener" "mi-listener" {
  load_balancer_arn = aws_lb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.mi-target-group.arn
  }
}