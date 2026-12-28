# Threat model de Vigía

Versión 2, aprobada el 2026-12-21 al cierre de la Fase 1. La versión 1 se aprobó el 2026-12-16.
Método: STRIDE por límite de confianza. Se actualiza al cierre de cada fase como parte de la
Definition of Done.

## Límites de confianza

- GitHub → AWS (pipeline con OIDC)
- Cuenta de administración → vigia-dev (SCP y break-glass)
- Internet → frontend y API
- Navegador → S3 (subida con URL prefirmada)
- App → Bedrock (IA con texto no confiable)
- Links compartidos y remediación

## Amenazas

| # | Límite | Amenaza | Mitigación | Fase |
|---|---|---|---|---|
| 1 | GitHub → AWS | (S) Un workflow de otro repo o rama asume el rol | Condiciones `aud` y `sub` exactas, con IDs inmutables del dueño y del repositorio (formato inmutable de GitHub, contra repojacking; ADR 0002); el rol de apply solo lo asume el environment `prod` | 0 |
| 2 | GitHub → AWS | (T) Un PR modifica el workflow para abusar del rol de plan | Rol de plan de solo lectura; nunca `pull_request_target` | 0 |
| 3 | GitHub → AWS | (T) Action de terceros comprometida (supply chain) | Actions y hooks fijados por SHA, actualizados con Dependabot | 0 |
| 4 | GitHub → AWS | (I) Valores sensibles expuestos en logs del `plan` | Variables `sensitive`; state cifrado y privado; planes fuera de Git; IDs de cuenta y nombre del bucket del state enmascarados en los logs (`add-mask`) y en el resumen del job (`sed`) | 0 y 1 |
| 5 | GitHub → AWS | (R) No saber qué ejecución aplicó un cambio | `role-session-name` con el ID del run y CloudTrail | 0 y 1 |
| 6 | GitHub → AWS | (E) Rol de apply con permisos amplios | Aprobación manual del environment; el rol vive en vigia-dev, fuera de la cuenta de administración; las SCP le impiden apagar la seguridad y operar fuera de `us-east-1` (ADR 0003); se acota con IAM Access Analyzer | 0, 1 y 8 |
| 7 | Internet → frontend y API | (S) Robo de cuentas por credential stuffing | Cognito con MFA obligatorio; rate limiting en WAF | 4 |
| 8 | Internet → frontend y API | (E) Acceso a documentos de otro usuario (IDOR) | Autorización con el `sub` del token, nunca con IDs del cliente | 4 |
| 9 | Internet → frontend y API | (D) Abuso de la API que dispara costos | Throttling en API Gateway, reglas rate-based en WAF, Budgets | 4 |
| 10 | Internet → frontend y API | (I) XSS que roba la sesión | Content Security Policy y headers de seguridad en CloudFront | 5 |
| 11 | Navegador → S3 | (T) Subida de malware | GuardDuty Malware Protection y lectura bloqueada hasta el escaneo (TBAC) | 2 |
| 12 | Navegador → S3 | (D) Archivos enormes o subidas masivas | URL prefirmada corta con límite de tamaño y tipo; cuota por usuario | 2 |
| 13 | App → Bedrock | (E) Prompt injection desde documentos o findings | Lista de runbooks permitidos, JSON schema, Guardrails y aprobación humana | 3 y 6 |
| 14 | App → Bedrock | (I) El resumen expone PII | Filtro de información sensible en Guardrails; el resumen hereda los permisos del documento | 3 |
| 15 | Links compartidos | (I) Link filtrado usado por terceros | Expiración corta, revocación, registro de descargas y detección en Vigía | 2 y 6 |
| 16 | Remediación | (S) Aprobación por alguien sin rol admin | El backend valida el grupo admin; el task token nunca llega al navegador | 7 |
| 17 | Remediación | (E) Runbook con permisos excesivos | Un rol por runbook; solo acciones reversibles | 7 |
| 18 | Remediación | (R) Aprobaciones sin rastro | Registro de quién aprobó, cuándo y qué propuso el modelo | 7 |
| 19 | GitHub → AWS | (T) Con el rol de apply, un atacante apaga CloudTrail, GuardDuty, Config, Security Hub o Access Analyzer para operar sin ser visto | SCP que niega detenerlos o borrarlos, aplicada fuera del pipeline (ADR 0003); las modificaciones que no los apagan se detectan con CloudTrail, Config y Security Hub | 1 |
| 20 | GitHub → AWS | (R) Alteración o borrado de los logs de auditoría | Validación de integridad del trail; bucket versionado que niega borrar objetos a todos; clave KMS propia; la SCP niega borrar el trail | 1 |
| 21 | GitHub → AWS | (I) Los logs exponen ARNs, IPs y nombres de recursos | Bucket privado con Block Public Access, TLS obligatorio y cifrado con clave propia; el rol de plan no puede leer objetos fuera del bucket del state | 1 |
| 22 | Administración → vigia-dev | (E) Un pipeline comprometido relaja sus propias SCP | Las SCP no se delegan a `vigia-dev`; solo las cambia `AdminOrg`, con MFA y sesión de 1 hora (ADR 0003) | 1 |
| 23 | GitHub → AWS | (D) El lab queda encendido y genera costo o exposición | `enable_lab = false` por defecto; recursos sin acceso real (sin internet gateway, bloqueo de acceso público de VPC y rol sin permisos); encenderlo y apagarlo exige PR y aprobación; Budgets y alerta de anomalías | 1 |
| 24 | Administración → vigia-dev | (S) Una credencial de larga duración olvidada en la cuenta de administración, donde las SCP no aplican | Sin usuarios IAM: las personas entran con Identity Center; la Definition of Done de cada fase verifica que no existan usuarios IAM en ninguna cuenta (incidente H-01) | 1 |

## Riesgos aceptados

- El proyecto vive en una sola cuenta miembro (vigia-dev), sin separar dev y prod. La cuenta de administración no aloja recursos.
- Un único aprobador, sin separación de funciones.
- El rol de apply es amplio hasta la Fase 8.
- Los logs de auditoría viven en la misma cuenta que los recursos, sin una cuenta Log Archive separada.
- GuardDuty y Security Hub CSPM operan solo en `us-east-1` y sin cuenta de seguridad delegada. La SCP de región impide crear recursos en las demás regiones.
- Las SCP bloquean apagar los servicios de seguridad, pero no modificarlos. Por ejemplo, `guardduty:UpdateDetector` puede suspender el detector sin borrarlo. Esas modificaciones se detectan, pero no se bloquean (ADR 0003).

## Decisiones de triage de Security Hub CSPM (FSBP)

La línea base del 20 dic 2026 mostró 26 controles fallando. Cada uno se corrigió o quedó con una
decisión documentada. Al terminar, el puntaje de FSBP fue de 96 %.

| Controles | Decisión | Razón |
|---|---|---|
| SSM.6, SSM.7, EC2.172, EC2.182, IAM.7 | Corregidos con Terraform (módulo `security-baseline`) | Ajustes de cuenta sin costo |
| EC2.2, EC2.6, EC2.10, EC2.15, EC2.55 a EC2.58, EC2.60 | Corregidos al eliminar la VPC por defecto de `us-east-1` | Vigía no usa esa VPC, y no tenía interfaces de red |
| Account.1 | Corregido a mano: contacto de seguridad cargado | Es un dato personal y no se guarda en el repo |
| Inspector.1 e Inspector.2 | Desactivados, con la razón en el código | Sin EC2 ni ECR: Vigía es serverless y las Lambda se despliegan como zip |
| Inspector.3 e Inspector.4 | Reactivados en el paso 2.6 (módulo `inspector`), con la razón en el código | Inspector escanea el código y las dependencias de la Lambda de subida. La SCP impide desactivarlo |
| GuardDuty.7, .11, .12, .13 | Desactivados, con la razón en el código | Sin EKS, ECS ni EC2 donde instalar agentes de Runtime Monitoring |
| Macie.1 | Desactivado, con la razón en el código | Los datos personales se detectarán con Comprehend en la Fase 3. Macie se reevalúa entonces |
| CloudTrail.5 | Suprimido, con nota | Igual a la excepción `CKV2_AWS_10` de Checkov: el trail no envía a CloudWatch Logs |
| S3.9 | Suprimido en el bucket de logs y en el del state, con nota | Igual a la excepción `CKV_AWS_18` de Checkov: el acceso se audita con data events de CloudTrail |

## Incidentes

### H-01: llave de administrador de larga duración en la cuenta de administración

- **Detección (18 dic 2026):** al configurar el perfil de `AdminOrg` apareció, en el archivo local
  de credenciales de la CLI, una llave de acceso activa de un usuario IAM del grupo Administrators
  de la cuenta de administración. Existía desde el 3 sep 2026, de un proyecto anterior. Las SCP no
  la habrían limitado, porque no aplican a la cuenta de administración.
- **Investigación:** se revisó CloudTrail en todas las regiones. Toda la actividad de la llave vino
  de la CLI de AWS y de direcciones IP reconocidas. El recorrido por regiones del 5 nov fue una
  auditoría de limpieza de solo lectura.
- **Respuesta:** la llave se desactivó; el usuario y el grupo Administrators se eliminaron, y se
  borró el archivo local de credenciales. Estado: cerrado, sin indicios de uso indebido.
- **Brecha de visibilidad:** el historial de eventos de CloudTrail cubre 90 días, así que las dos
  primeras semanas de la llave no se pudieron revisar.
- **Lección:** la Fase 0 verificó el root y `vigia-dev`, pero no inventarió los usuarios IAM que ya
  existían en la cuenta de administración. Ese control entró en la Definition of Done y en la
  amenaza #24.
