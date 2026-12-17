# Threat model de Vigía

Versión 1, aprobada el 2026-12-16. Método: STRIDE por límite de confianza.
Se actualiza al cierre de cada fase como parte de la Definition of Done.

## Límites de confianza

- GitHub → AWS (pipeline con OIDC)
- Internet → frontend y API
- Navegador → S3 (subida con URL prefirmada)
- App → Bedrock (IA con texto no confiable)
- Links compartidos y remediación

## Amenazas

| # | Límite | Amenaza | Mitigación | Fase |
|---|---|---|---|---|
| 1 | GitHub → AWS | (S) Un workflow de otro repo o rama asume el rol | Condiciones `aud` y `sub` exactas, con IDs inmutables del dueño y del repositorio (formato inmutable de GitHub, contra repojacking); el rol de apply solo lo asume el environment `prod` | 0 |
| 2 | GitHub → AWS | (T) Un PR modifica el workflow para abusar del rol de plan | Rol de plan de solo lectura; nunca `pull_request_target` | 0 |
| 3 | GitHub → AWS | (T) Action de terceros comprometida (supply chain) | Actions y hooks fijados por SHA, actualizados con Dependabot | 0 |
| 4 | GitHub → AWS | (I) Valores sensibles expuestos en logs del `plan` | Variables `sensitive`; state cifrado y privado; planes fuera de Git | 0 |
| 5 | GitHub → AWS | (R) No saber qué ejecución aplicó un cambio | `role-session-name` con el ID del run y CloudTrail | 0 y 1 |
| 6 | GitHub → AWS | (E) Rol de apply con permisos amplios | Aprobación manual del environment; el rol vive en vigia-dev, fuera de la cuenta de administración; se acota con IAM Access Analyzer | 0 y 8 |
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

## Riesgos aceptados

- El proyecto vive en una sola cuenta miembro (vigia-dev), sin separar dev y prod. La cuenta de administración no aloja recursos.
- Un único aprobador, sin separación de funciones.
- El rol de apply es amplio hasta la Fase 8.
