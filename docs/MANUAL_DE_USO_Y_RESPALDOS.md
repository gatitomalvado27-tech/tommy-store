# Tommy Store — Manual de Uso, Instalación y Respaldos

## 1. Arquitectura y Estructura del Proyecto
Aplicación multiplataforma construida con **Flutter + Dart (Material Design 3)** y conectada a **Firebase** (`tommy-store-col`, plan gratuito Spark):

```text
lib/
├── main.dart                     # Inicialización Firebase + Riverpod + es_CO
├── app/
│   ├── app.dart                  # MaterialApp.router + tema Editorial Warm Minimalism
│   ├── router/app_router.dart    # GoRouter persistente con Splash, Auth y guards por rol
│   ├── shell/main_shell_screen.dart # Navegación adaptable + gestos deslizar izq/der
│   └── theme/                    # Colores y tipografía (Plus Jakarta Sans + Inter)
├── core/
│   ├── formatters/cop_formatter.dart  # Pesos colombianos (int COP)
│   ├── sizing/                   # Motor global de tallas (EU/US/UK/CM por género)
│   ├── utils/                    # Imágenes optimizadas + generador nativo Excel .xlsx
│   └── widgets/                  # Componentes reutilizables
└── features/
    ├── auth/                     # Firebase Auth + roles + creación de vendedores
    ├── onboarding/               # Asistente de configuración inicial (stores/main)
    ├── dashboard/                # Dashboard Ejecutivo (Dueño) vs. Operativo (Vendedor)
    ├── inventory/                # Productos, variantes, fotos, matriz, QR y escáner cámara
    ├── sales/                    # POS, carrito, pagos mixtos, comprobante PDF/WhatsApp
    ├── customers/                # Clientes, apartados (stock reservado) y créditos
    ├── purchases/                # Proveedores y compras (Promedio Ponderado + fletes)
    ├── returns_exchanges/        # Cambios de talla y devoluciones (inmutable)
    ├── layaways_credits/         # Repositorio transaccional de apartados y créditos
    ├── accounting/               # Rentabilidad, gastos, cierre de caja y valoración stock
    ├── reports/                  # Gráficos fl_chart, rankings y exportación Excel/CSV/PDF
    ├── users/                    # Administración de vendedores y permisos (Solo Dueño)
    └── settings/                 # Datos de tienda, tallas globales y guía de respaldos
```

---

## 2. Instalación y Actualizaciones Automáticas (GitHub Releases)
El APK optimizado de producción se genera en:
* `Tommy_Store_v1.1.0.apk` (copiado en la raíz del proyecto para compartir fácilmente por primera vez) y en `build/app/outputs/flutter-apk/app-release.apk`.

### Instalación por primera vez en un celular Android:
1. Envía `Tommy_Store_v1.1.0.apk` al celular (solo es necesario hacerlo la primera vez).
2. Abre el archivo, acepta *Instalar aplicaciones desconocidas* si lo solicita y pulsa **Instalar**.
3. Verás la app **Tommy Store** con su logo oficial en la pantalla de inicio.

### Cómo actualizar todos los celulares sin volver a compartir el APK:
El proyecto está conectado a tu repositorio GitHub **`gatitomalvado27-tech/tommy-store`**:
* **Para publicar una futura actualización desde tu PC:** incrementa `version:` en `pubspec.yaml` (ej. `1.2.0+3`) y ejecuta en PowerShell:
  ```powershell
  .\publicar_actualizacion.ps1 -Version "1.2.0" -Notas "Descripción de mejoras"
  ```
  *(También cuenta con GitHub Actions en `.github/workflows/release-apk.yml` para compilar automáticamente al subir un tag `v*`).*
* **En los celulares de la tienda (Dueño y Vendedores):** la pestaña **Más** detecta automáticamente que hay una nueva versión disponible en GitHub y muestra un aviso verde **"Nueva versión disponible · Toca para actualizar"** (también accesible desde **Más → Actualizar Aplicación (GitHub)**). Con un toque descarga el APK nuevo y abre el instalador de Android conservando todos los datos y la sesión activa.

---

## 3. Manual Básico de Uso

### Propietario (`owner`)
1. **Inventario:** Crea productos en **Inventario → `+ Nuevo`** subiendo hasta 4 fotos desde cámara o galería, asignando precio de venta, costo de adquisición privado y matriz inicial de colores y tallas. En la ficha puedes tocar el **lápiz** para editar/eliminar o tocar cualquier número de la matriz para ajustar stock.
2. **Sistema Global de Tallas:** Toca **`Tallas: EU`** arriba (o **Más → Configuración**) para alternar entre `EU`, `US`, `UK` y `CM`. Las tallas originales guardadas en Firestore nunca se alteran.
3. **Compras y Proveedores:** En **Más → Compras y Proveedores**, registra tus proveedores e ingresos de mercancía; el sistema suma unidades y recalcula el **Costo Promedio Ponderado** prorrateando el flete.
4. **Punto de Venta (POS):** Selecciona productos (o escanea su QR), elige color y talla, cobra con pago único o **Pago Mixto** y comparte el comprobante PDF por WhatsApp.
5. **Finanzas y Cierre de Caja:** En **Más → Finanzas, Gastos y Caja** consulta tu estado de resultados, pulsa **Sincronizar** si tus vendedores registraron ventas (para calcular su CMV privado), registra gastos operativos y realiza apertura/cierre de caja diario.
6. **Reportes y Exportación:** En **Más → Reportes** revisa gráficos, mercancía sin movimiento y descarga reportes reales en **Excel (`.xlsx`)**, **CSV** o **PDF**.

### Vendedor (`seller`)
* Puede consultar inventario (tallas, colores, existencias y precios de venta), usar el escáner, registrar ventas con pago mixto, compartir comprobantes PDF, gestionar clientes/apartados/créditos y realizar cambios/devoluciones si tiene permiso.
* **Aislamiento de seguridad real en servidor (`firestore.rules`):** Nunca puede consultar `variant_costs`, `sale_financials`, `purchases`, `suppliers`, `expenses` ni `audit_logs`.

---

## 4. Procedimiento de Respaldo y Recuperación
> **Importante:** Exportar a Excel/CSV sirve para contabilidad y auditoría rápida, pero **no reemplaza** un respaldo completo de la base de datos.

1. **Respaldo operativo semanal (gratis):** Entra a **Más → Reportes → Excel (.xlsx)** y guarda el archivo en tu Google Drive o correo del negocio.
2. **Respaldo completo de Firestore (recuperación ante desastres):**
   * En [Google Cloud Console](https://console.cloud.google.com/) selecciona el proyecto **`tommy-store-col`** → **Firestore → Backups** (o **Import/Export**).
   * Para activar respaldos automáticos diarios y *Point-in-Time Recovery (PITR)* en Google Cloud se requiere tener el plan Blaze activo en ese momento; desde allí podrás restaurar la base de datos completa a un punto anterior en el tiempo ante cualquier pérdida accidental.

---

## 5. Funcionalidades Implementadas y Limitaciones Conocidas

### Implementado y verificado
* Autenticación individual con sesión persistente (`Firebase Auth`) y roles protegidos en servidor (`firestore.rules`).
* Asistente inicial, configuración global de tallas (`EU/US/UK/CM`) con tablas diferenciadas por género.
* Catálogo visual tipo boutique con fotos (cámara/galería), variantes Talla × Color, edición/eliminación con lápiz, generación de QR y escáner con cámara.
* POS transaccional con idempotencia (evita doble descuento), pagos mixtos y comprobantes PDF compartibles por WhatsApp.
* Clientes, apartados con reserva real de stock (`reservedStock`), créditos, compras a proveedores con Promedio Ponderado y cambios/devoluciones sin alterar ventas originales.
* Contabilidad (Ventas netas, CMV, Utilidad bruta y neta), gastos editables, apertura/cierre de caja, valoración de inventario, gráficos `fl_chart` y exportación Excel (`.xlsx`), CSV y PDF.

### Limitaciones conocidas (transparencia técnica)
1. **Plan Spark gratuito (sin Blaze):** Al no usar Cloud Functions ni Firebase Storage Blaze, las fotos se almacenan comprimidas (máx. 4 por producto) directamente en Firestore, y las ventas registradas por vendedores requieren que el Dueño pulse *Sincronizar* en Finanzas para calcular el CMV en `sale_financials`.
2. **Comprobantes no fiscales:** Los recibos PDF generados son comprobantes comerciales internos; no constituyen factura electrónica DIAN. Si a futuro la tienda requiere facturación electrónica, debe integrarse un proveedor tecnológico autorizado.
3. **Conectividad para operaciones críticas:** Las transacciones atómicas de venta, compras, apartados y cambios requieren conexión a internet para validar existencias reales en Firestore y evitar ventas simultáneas del último par/prenda.
4. **Firma del APK:** El `app-release.apk` actual está firmado con la llave de desarrollo local (perfecto para instalación directa en teléfonos de tu tienda). Si deseas publicarlo en Google Play Store en el futuro, se deberá generar un `keystore` de producción propio.
