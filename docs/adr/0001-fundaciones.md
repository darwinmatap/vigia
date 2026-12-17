# ADR 0001: Fundaciones de la cuenta y del entorno

- Estado: Aceptado
- Fecha: 2026-12-17
- Autor: Darwin Mata

## Contexto

Vigía se despliega en AWS desde un repositorio público. Desde el día 1 necesita tres cosas:
cero credenciales de larga duración, el gasto bajo control y un entorno local que se comporte
igual que el pipeline.

## Decisiones

1. **Región única `us-east-1`.** Por la disponibilidad de modelos de Bedrock y de servicios nuevos.
   IAM Identity Center queda en esta región.
2. **Cuenta miembro `vigia-dev` en AWS Organizations.** Todos los recursos viven ahí. La cuenta de
   administración se usa solo para identidad y facturación. Así se pueden aplicar SCP, que no alcanzan
   a la cuenta de administración, y un compromiso del pipeline queda contenido en `vigia-dev`.
3. **Root bajo llave.** MFA en el root de la cuenta de administración. En las cuentas miembro, las
   credenciales de root se eliminan con la gestión centralizada del acceso root.
4. **Las personas entran con IAM Identity Center.** Instancia de región única, grupo `Admins` y dos
   permission sets: `AdminVigia` (sesión de 4 h, en `vigia-dev`) y `AdminOrg` (sesión de 1 h, en la
   cuenta de administración).
5. **El pipeline entra con OIDC de GitHub.** Roles separados para `plan` y `apply`. No existen IAM
   users con access keys.
6. **Terraform 1.17 o superior**, con state en S3 y locking nativo (`use_lockfile`), sin DynamoDB.
7. **Control de costos en la cuenta de administración.** Un presupuesto global, uno del proyecto y
   Cost Anomaly Detection con umbral de 5 USD.
8. **Entorno local en WSL 2 con Ubuntu 24.04**, el mismo sistema operativo que los runners. Las
   herramientas se instalan verificando su integridad (huella GPG de HashiCorp, checksum de tflint) y
   los hooks de pre-commit quedan fijados por SHA.
9. **Repositorio público protegido.** Secret scanning con push protection, Dependabot (alertas,
   malware y security updates), CodeQL en default setup y un ruleset en `main` que exige PR.

## Alternativas consideradas

- **Identity Center multi-región:** descartada. Exige una clave KMS administrada por el cliente, con
  costo, y la resiliencia entre regiones no aporta en un lab.
- **Desplegar en la cuenta de administración:** descartada. Las SCP no la alcanzan, y un rol de apply
  comprometido podría modificar Organizations o Identity Center.
- **IAM users con access keys** para la CLI o el pipeline: descartada. Son credenciales de larga
  duración.
- **PowerShell nativo:** descartado. Los hooks basados en bash fallan y el entorno difiere del pipeline.
- **Locking del state con DynamoDB:** descartado. Está deprecado en Terraform.

## Consecuencias

- Positivo: no hay credenciales permanentes en ninguna parte.
- Positivo: un compromiso del pipeline queda limitado a `vigia-dev`.
- Negativo: una sola cuenta de workloads, sin separar dev y prod. Es un riesgo aceptado en el threat model.
- Negativo: el rol de apply es amplio hasta la Fase 8.
- Negativo: el proyecto asume un entorno Linux; quien trabaje desde Windows debe usar WSL o un contenedor.
