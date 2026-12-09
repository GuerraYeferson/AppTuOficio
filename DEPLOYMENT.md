# Preparar TuOficio para acceso remoto gratuito

Esta configuracion usa Render para la API, Neon para PostgreSQL y Cloudflare R2
para las fotos. Requiere crear las cuentas y cargar los secretos manualmente;
no se incluyen credenciales en el repositorio.

## Configuracion de servicios

1. Crea una base PostgreSQL en Neon y guarda la cadena de conexion con SSL.
2. Crea un bucket privado en Cloudflare R2 y una clave de API S3. Guarda estos
   valores para ingresarlos en Render:
   - `AWS_BUCKET`: nombre del bucket
   - `AWS_ENDPOINT`: endpoint S3 de la cuenta R2
   - `AWS_ACCESS_KEY_ID` y `AWS_SECRET_ACCESS_KEY`: credenciales de esa clave
   - `AWS_DEFAULT_REGION=auto`
   - `AWS_USE_PATH_STYLE_ENDPOINT=true`
3. Genera una `APP_KEY` para produccion desde `backend` con
   `php artisan key:generate --show` y guárdala solo en Render.
4. Sube el repositorio a GitHub y crea un Blueprint en Render seleccionando
   `render.yaml`. Cuando Render solicite las variables secretas, ingresa
   `APP_KEY`, `DB_URL` y las credenciales de R2. El servicio escucha en `/up` y
   ejecuta las migraciones al iniciar.
5. Después del primer despliegue, configura `APP_URL` con la URL HTTPS asignada
   al servicio Render.

No uses el `.env` local en el servidor ni subas claves al repositorio.

## Compilar la app para el servidor remoto

Cuando Render muestre la URL del servicio, reemplaza `<api-url>` por el dominio
asignado, sin `https://`:

```powershell
cd app
flutter build apk --release --dart-define=API_BASE_URL=https://<api-url>/api
```

Para desarrollo conectado a la misma API:

```powershell
flutter run --dart-define=API_BASE_URL=https://<api-url>/api
```

El teléfono necesita acceso a internet. El plan gratuito de Render puede
detenerse tras inactividad y tardar en despertar; Neon y R2 también aplican
cuotas gratuitas. Revisa sus límites vigentes antes de publicar para usuarios.
