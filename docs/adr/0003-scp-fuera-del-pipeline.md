# ADR 0003: Las SCP viven fuera del pipeline

- Estado: Aceptado
- Fecha: 2026-12-21
- Autor: Darwin Mata

## Contexto

El rol de apply tiene `AdministratorAccess` en `vigia-dev` hasta la Fase 8 (riesgo aceptado del
threat model). En la Fase 1, ese mismo pipeline despliega los servicios que lo vigilan: CloudTrail,
GuardDuty, AWS Config, Security Hub CSPM e IAM Access Analyzer. Si alguien comprometiera el
pipeline, lo primero que intentaría sería apagarlos para operar sin ser visto (amenaza #19).

Una política IAM dentro de `vigia-dev` no alcanza para evitarlo, porque el rol de apply puede
modificar casi todo IAM en esa cuenta. Las SCP de AWS Organizations se evalúan por encima de IAM y
limitan a todos los principales de una cuenta miembro, incluidos su usuario root y cualquier rol con
permisos de administrador. Solo se gestionan desde la cuenta de administración o desde una cuenta a
la que se delegue esa gestión.

La regla que guía esta decisión: lo que vigila al pipeline no puede estar bajo el control del
pipeline.

## Decisiones

1. **Dos SCP adjuntas a `vigia-dev`.**
   - `vigia-proteger-seguridad` niega salir de la organización y detener o borrar CloudTrail,
     GuardDuty, Security Hub CSPM, AWS Config y el analizador de IAM Access Analyzer.
   - `vigia-restringir-regiones` niega cualquier acción fuera de `us-east-1`, salvo las de los
     servicios globales: IAM, STS, Organizations, CloudFront, Route 53, Budgets, Cost Explorer,
     Account, Health y Support.

   `FullAWSAccess` sigue adjunta, y las SCP propias solo restan permisos.
2. **El pipeline no aplica las SCP.** Se escriben como JSON en `org/scp/`, se revisan por PR y
   pre-commit valida su sintaxis (`check-json`). Las aplica a mano el permission set `AdminOrg`, con
   MFA y una sesión de 1 hora. La gestión de políticas no se delega a `vigia-dev`.
3. **Las SCP bloquean apagar, no configurar.** El pipeline puede crear y actualizar los servicios de
   seguridad, pero no detenerlos ni borrarlos. Los cambios de configuración no se bloquean: se
   detectan con CloudTrail, Config y Security Hub CSPM.
4. **Cada cambio se valida antes y después de aplicarlo.** Antes, con `validate-policy` de IAM
   Access Analyzer para el tipo SCP, que debe terminar sin hallazgos. Después, con pruebas: una
   acción prohibida debe fallar con un deny explícito de la SCP, y una permitida debe seguir
   funcionando. Al final se compara lo que hay en AWS con el JSON del repo.
   `organizations:LeaveOrganization` nunca se prueba, porque si la SCP fallara el efecto sería
   irreversible.
5. **La excepción para Bedrock se agrega en la Fase 3.** La inferencia entre regiones envía
   pedidos a otras regiones, y la SCP de región los bloquearía. Las regiones exactas dependen del
   perfil de inferencia del modelo que se elija, así que la excepción se escribe junto con Bedrock y
   no antes.
6. **Break-glass.** Si un cambio legítimo necesita una acción negada, por ejemplo al desmantelar el
   proyecto, `AdminOrg` separa la SCP de `vigia-dev`, se hace el cambio y se vuelve a adjuntar la
   SCP. Todo queda registrado en CloudTrail de la cuenta de administración. El rol
   `OrganizationAccountAccessRole` no sirve para esto, porque las SCP también lo limitan.

## Alternativas consideradas

- **Aplicar las SCP desde el pipeline**, con un rol en la cuenta de administración o delegando la
  gestión de políticas a `vigia-dev`: descartado. Un pipeline comprometido podría relajar sus
  propios límites (amenaza #22), y un rol del pipeline en la cuenta de administración contradice el
  ADR 0001.
- **Barandas solo con IAM en `vigia-dev`:** descartado. El rol de apply podría modificarlas.
- **Negar también las modificaciones**, como `cloudtrail:UpdateTrail` o
  `guardduty:UpdateDetector`: descartado por ahora. Impediría que el pipeline gestione esos
  servicios con Terraform.
- **AWS Control Tower:** descartado. Agrega cuentas y costo que no se justifican con una sola cuenta
  de workloads.

## Consecuencias

- Positivo: ni siquiera `AdministratorAccess` en `vigia-dev` puede apagar la auditoría o la
  detección, ni crear recursos fuera de `us-east-1`.
- Positivo: las SCP están versionadas y se revisan por PR, aunque se apliquen a mano.
- Negativo: `terraform destroy` sobre esos servicios falla. Desmantelar el proyecto requiere el
  break-glass.
- Negativo: como se aplican a mano, lo que hay en AWS se puede desviar del repo. Se compara al
  aplicar cada cambio y al cerrar cada fase.
- Brecha residual: una modificación puede debilitar un servicio sin apagarlo. El caso más claro es
  `guardduty:UpdateDetector`, que puede suspender el detector sin borrarlo. Esa acción se detecta,
  pero no se bloquea.
- Por evaluar: proteger también la clave KMS de los logs (`kms:ScheduleKeyDeletion`) y la política
  del bucket de auditoría.
