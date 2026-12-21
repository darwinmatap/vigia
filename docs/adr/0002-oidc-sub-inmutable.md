# ADR 0002: Sub inmutable en la confianza OIDC del pipeline

- Estado: Aceptado
- Fecha: 2026-12-21
- Autor: Darwin Mata

## Contexto

El pipeline entra a AWS sin credenciales guardadas. GitHub emite un token OIDC por cada job, y los
roles `vigia-gha-plan` y `vigia-gha-apply` lo cambian por credenciales temporales (ADR 0001). Para
decidir si un token puede asumir un rol, AWS compara dos claims: `aud` y `sub`.

En el formato clásico, el `sub` se arma solo con nombres, por ejemplo
`repo:darwinmatap/vigia:pull_request`. Los nombres de usuarios y repositorios se pueden cambiar,
transferir o volver a registrar. Si un nombre quedara libre, quien lo registre podría emitir tokens
con el mismo `sub` y asumir los roles. Ese ataque se conoce como repojacking.

GitHub agregó un formato inmutable que incluye el ID numérico del dueño y del repositorio:
`repo:OWNER@OWNER_ID/REPO@REPO_ID:...`. Esos IDs se asignan una sola vez y no se reutilizan. Los
repositorios creados después del 15 de julio de 2026 usan este formato por defecto, y `vigia` es
posterior a esa fecha.

## Decisiones

1. **La confianza exige el `sub` exacto, en formato inmutable.** La condición es `StringEquals`,
   sin comodines:
   - `vigia-gha-plan`: `repo:darwinmatap@OWNER_ID/vigia@REPO_ID:pull_request`.
   - `vigia-gha-apply`: `repo:darwinmatap@OWNER_ID/vigia@REPO_ID:environment:prod`.
2. **El `aud` también es exacto:** `sts.amazonaws.com`.
3. **Un `sub` distinto por rol.** El rol de plan solo acepta tokens de eventos `pull_request`. El de
   apply solo acepta jobs del environment `prod`, que exige aprobación manual. Un push a una rama o
   una ejecución manual del workflow no puede asumir ninguno de los dos.
4. **Los IDs viven en `bootstrap/variables.tf`** (`github_owner_id` y `github_repo_id`). No son
   secretos, porque la API de GitHub los muestra públicamente. Solo se cambian con un apply de
   bootstrap: el pipeline no puede tocar estas trust policies, porque la baranda
   `DenyPipelineIdentityChanges` del rol de apply se lo impide.
5. **Verificación.** Al activar IAM Access Analyzer (paso 1.2), los dos roles aparecieron como
   acceso externo por OIDC. Antes de archivar esos hallazgos se revisó el `sub` de cada trust policy.

## Alternativas consideradas

- **`sub` con nombres (formato clásico):** descartado. Queda expuesto al repojacking.
- **Comodines, como `repo:darwinmatap/vigia:*`:** descartado. Cualquier rama, evento o environment
  del repositorio podría asumir los roles, incluido el de apply.
- **Personalizar el `sub` con la API de GitHub** para incluir otros claims: descartado. Agrega una
  configuración que vive fuera del código, y el formato inmutable ya trae los IDs.

## Consecuencias

- Positivo: aunque alguien registre en el futuro el nombre `darwinmatap` o `vigia`, sus tokens
  traerán otros IDs y AWS los rechazará.
- Positivo: la confianza está declarada en Terraform y se revisa por PR.
- Negativo: el `sub` todavía incluye los nombres. Renombrar el usuario o el repositorio cambia el
  `sub`, y hay que actualizar las variables y aplicar bootstrap antes de que el pipeline vuelva a
  entrar.
- Negativo: transferir el repositorio a otro dueño cambia el ID del dueño, con el mismo efecto.
  Recrear el repositorio cambia su ID.
- Negativo: el formato inmutable existe solo en GitHub.com, no en GitHub Enterprise Server.
