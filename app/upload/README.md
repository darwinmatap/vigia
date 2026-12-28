# upload

Lambda que firma subidas a S3 para Vigía. Se invoca directo por IAM (sin API
pública), valida la solicitud y, si es válida, devuelve una URL y campos de
un POST prefirmado (`s3:generate_presigned_post`) para que el cliente suba el
archivo directamente al bucket. La función nunca lee ni toca los bytes del
archivo: una vez subido, GuardDuty Malware Protection lo escanea y la
política del bucket mantiene el objeto ilegible hasta que tenga la etiqueta
`NO_THREATS_FOUND`.

Runtime objetivo: Python 3.14 en arm64 (Lambda). El código es compatible con
Python 3.12+ para poder correr las pruebas en local sin ese runtime.

## Entrada

Invocación directa (event de Lambda), solo estas dos claves:

```json
{"content_type": "application/pdf", "size": 123456}
```

- `content_type`: exactamente `application/pdf`, `image/png` o `image/jpeg`
  (sin parámetros, sin variantes, sin normalizar mayúsculas/minúsculas).
- `size`: entero positivo (no booleano) en bytes, hasta `MAX_BYTES`.

Cualquier clave faltante, sobrante, o un `event` que no sea un objeto,
produce `invalid_request`.

## Salida

Éxito:

```json
{
  "status": "ok",
  "key": "uploads/<uuid4>.pdf",
  "expires_in": 300,
  "upload": {"url": "...", "fields": {"...": "..."}}
}
```

Error (la respuesta nunca repite lo que envió el cliente):

```json
{"status": "error", "error": "invalid_request"}
```

Códigos posibles: `invalid_request`, `unsupported_type`, `invalid_size`,
`too_large`, `configuration_error`, `internal_error`.

`internal_error` aparece cuando falla la firma (`BotoCoreError` o
`ClientError` de botocore). El log registra `result: "error"` y solo el
nombre de la clase en `error_type`, nunca el mensaje ni la traza.

## Configuración (variables de entorno)

| Variable           | Obligatoria | Por defecto | Notas                              |
|---------------------|:-----------:|-------------|-------------------------------------|
| `BUCKET_NAME`        | sí          | —           | Bucket destino.                     |
| `UPLOAD_PREFIX`       | no          | `uploads/`  | Debe cumplir `^[a-z0-9-]+/$`.        |
| `MAX_BYTES`           | no          | `10485760`  | Entero positivo.                     |
| `URL_TTL_SECONDS`     | no          | `300`       | Entero positivo, máximo `300`.       |

Si algo en la configuración no es válido, la función responde
`configuration_error` sin intentar firmar nada.

## Seguridad

- La clave del objeto (`UPLOAD_PREFIX` + `uuid4` + extensión fija según el
  tipo validado) nunca incluye datos enviados por el cliente.
- El POST firmado no incluye campos de cifrado
  (`x-amz-server-side-encryption*`), ACL ni tagging: el cliente no puede
  elegir cómo se cifra el objeto ni alterar su clasificación.
- Sin dependencias de terceros en runtime (boto3 ya viene en el runtime de
  Lambda). Sin `eval`, `exec`, `pickle` ni `subprocess`.
- Los logs son JSON estructurado con `aws_request_id`, resultado,
  `content_type` validado, `size` y `key`. Nunca se registran la URL, los
  `fields`, la firma, el token de sesión ni el evento completo.

## Pruebas

Las pruebas usan `unittest` (biblioteca estándar) y credenciales de AWS
falsas (`testing`, con token de sesión, como las de un rol):
`generate_presigned_post` firma localmente sin red. Cada prueba aísla
boto3 de tu `~/.aws` real (`AWS_CONFIG_FILE` y
`AWS_SHARED_CREDENTIALS_FILE` apuntan a `/dev/null`, sin `AWS_PROFILE`
ni `AWS_DEFAULT_PROFILE`, sin metadatos de EC2) y bloquea cualquier
conexión de red; todo se restaura al terminar cada prueba.

```bash
cd app/upload
python -m venv .venv

# Windows
.venv\Scripts\python -m pip install --require-hashes -r requirements-dev.txt
.venv\Scripts\python -m unittest discover -s tests -v

# macOS/Linux
.venv/bin/python -m pip install --require-hashes -r requirements-dev.txt
.venv/bin/python -m unittest discover -s tests -v
```

`requirements-dev.txt` está generado con `uv pip compile --generate-hashes`
(ver "Actualizar dependencias de desarrollo") a partir de
`requirements-dev.in` (solo `boto3`); instálalo con
`--require-hashes` para verificar la integridad de cada paquete.

## Actualizar dependencias de desarrollo

Desde `app/upload/`, con [uv](https://docs.astral.sh/uv/):

```bash
uv pip compile requirements-dev.in --generate-hashes --exclude-newer "$(date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%SZ)" --python-version 3.12 -o requirements-dev.txt
.venv/bin/pip install --require-hashes -r requirements-dev.txt
```

Dependabot solo propone actualizaciones de seguridad para este archivo. Las
de versión se hacen con este comando, por ejemplo una vez al mes.

`--exclude-newer` aplica la regla de esperar 7 días antes de usar
versiones nuevas. uv interpreta una fecha sin hora como el día completo,
así que pasar "hoy menos 7 días" dejaría entrar versiones con solo 6 días
y algunas horas de publicadas. Por eso se usa la marca de tiempo UTC exacta
de hace 7 días, calculada con `date`. El encabezado de
`requirements-dev.txt` registra el comando con la marca de tiempo ya
expandida, como evidencia de la fecha de corte usada.
