param(
  [Parameter(Mandatory = $true)]
  [string]$Version,
  [string]$Notas = "Mejoras y correcciones de Tommy Store"
)

# Uso rápido desde PowerShell:
# .\publicar_actualizacion.ps1 -Version "1.2.0" -Notas "Nuevas mejoras"
# Compila el APK de producción y lo publica en GitHub Releases para que todos
# los celulares con Tommy Store instalada reciban la actualización automáticamente.

$ErrorActionPreference = "Stop"
$tag = if ($Version.StartsWith("v")) { $Version } else { "v$Version" }

Write-Host "1. Compilando APK Release para $tag..."
flutter build apk --release

$apkSource = "build\app\outputs\flutter-apk\app-release.apk"
$apkNamed  = "build\app\outputs\flutter-apk\tommy-store-$tag.apk"
Copy-Item $apkSource $apkNamed -Force

Write-Host "2. Subiendo cambios y publicando Release $tag en GitHub..."
git add -A
git commit -m "Release $tag - $Notas" --allow-empty
git push origin main
gh release create $tag $apkNamed --title "Tommy Store $tag" --notes $Notas

Write-Host "¡Listo! Todos los teléfonos verán la actualización $tag en la app."
