# LAB (paso 1.6): recursos mal configurados A PROPÓSITO, para probar la detección.
# Ninguno da acceso real: no hay instancias ni internet gateway, y el rol no tiene permisos.
# Se enciende y se apaga con enable_lab en infra/envs/dev.

data "aws_organizations_organization" "this" {}
data "aws_partition" "current" {}

resource "aws_vpc" "lab" {
  # checkov:skip=CKV2_AWS_11: Hallazgo intencional del lab (EC2.6): VPC sin flow logs y sin tráfico posible.
  cidr_block = "10.99.0.0/24"

  tags = {
    Name = "${var.name_prefix}-lab"
  }
}

# Deja cerrado el security group por defecto: el lab no busca ese hallazgo.
resource "aws_default_security_group" "lab" {
  vpc_id = aws_vpc.lab.id
}

resource "aws_security_group" "ssh_abierto" {
  # checkov:skip=CKV2_AWS_5: Hallazgo intencional del lab: el security group no se asocia a ningún recurso.
  name        = "${var.name_prefix}-lab-ssh-abierto"
  description = "LAB: SSH abierto a internet a proposito, para probar la deteccion"
  vpc_id      = aws_vpc.lab.id
}

resource "aws_vpc_security_group_ingress_rule" "ssh_desde_internet" {
  # checkov:skip=CKV_AWS_24: Hallazgo intencional del lab: sin instancias ni internet gateway.
  security_group_id = aws_security_group.ssh_abierto.id
  description       = "LAB: SSH desde cualquier IP, a proposito"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

# Rol que confía en otra cuenta (la de administración) y no tiene NINGÚN permiso.
# El ID de esa cuenta se lee de Organizations: no queda escrito en el repo.
resource "aws_iam_role" "confia_externa" {
  name                 = "${var.name_prefix}-lab-confia-externa"
  description          = "LAB: confia en otra cuenta a proposito y no tiene permisos"
  max_session_duration = 3600
  assume_role_policy   = data.aws_iam_policy_document.confia_externa.json
}

data "aws_iam_policy_document" "confia_externa" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_organizations_organization.this.master_account_id}:root"]
    }
  }
}
