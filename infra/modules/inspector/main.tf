# Inspector solo para Lambda (paso 2.6). Sin EC2 ni ECR: Vigía no tiene instancias ni imágenes,
# y Security Hub mantiene Inspector.1 y Inspector.2 desactivados con ese motivo.
# - LAMBDA: vulnerabilidades conocidas en las dependencias del paquete y de las capas.
# - LAMBDA_CODE: problemas en el código propio (inyección, fugas de datos, criptografía débil).
# Costo: 0,90 USD por función al mes después de los 15 días de prueba.
# La SCP vigia-proteger-seguridad impide desactivarlo.
resource "aws_inspector2_enabler" "this" {
  account_ids    = [var.account_id]
  resource_types = ["LAMBDA", "LAMBDA_CODE"]
}
