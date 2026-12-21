# ZeldaOc

> **Instalación automática en 1 comando (Windows PowerShell):** copia, pega y pulsa **Enter**.

```powershell
irm https://raw.githubusercontent.com/sanjurjogon-crypto/ZeldaOc/main/instalar.ps1 | iex
```

### Instalar todo en un disco específico (ej. `D:` o un SSD externo)

Antes de descargar o instalar nada, el instalador detecta automáticamente los discos disponibles en tu equipo (con su nombre y GB libres) y te da a elegir con un menú numerado (`[1]`, `[2]`, etc.):
- Al elegir cualquier disco (por ejemplo `C:\` o `D:\`), creará ahí la **instalación portable oficial de Longshot** (`<Disco>:\ZeldaOc\`):
  ```text
  D:\ZeldaOc\
  ├── LongshotLauncher.exe
  └── Longshot\
      ├── .portable      (activa el modo portable oficial)
      ├── cache\         (caché de compilación y shaders)
      └── data\          (ajustes, perfiles, partidas, Longshot.exe y ~31 GB del juego)
  ```
  De este modo **todo se guarda en ese disco**.
- También incluye opción de escribir una carpeta personalizada o usar la instalación estándar en `AppData`.

Si quieres indicarlo directamente en **1 sola línea sin preguntas** (cambia `D` por tu disco):

```powershell
$env:ZELDA_DRIVE="D"; irm https://raw.githubusercontent.com/sanjurjogon-crypto/ZeldaOc/main/instalar.ps1 | iex
```

*(O una carpeta concreta con `$env:ZELDA_INSTALL_DIR="E:\Juegos\Zelda"`).*

---

## ¿Qué hace exactamente?

1. **Comprueba la última versión oficial de Longshot Launcher** desde [`git.magicbean.dev/MagicBeanDev/LongshotLauncher`](https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases).
   - Si ya tienes esa misma versión descargada/instalada, **no vuelve a descargarla**.
   - Si falta o hay una versión oficial más nueva, la descarga, verifica su `SHA256` y la instala en el disco elegido (con acceso directo en el Escritorio y Menú Inicio).
2. **Busca automáticamente tu archivo de Zelda** en el ordenador con el nombre exacto:
   ```text
   The Legend of Zelda Ocarina of Time [0400486024DEC000][v131072].nup
   ```
   *(Busca en la carpeta destino, Descargas, Escritorio, Documentos, Games y resto de unidades; si no lo encuentra, abre una ventana para seleccionarlo).*
3. **Vincula automáticamente ese archivo al port** (`launcher-settings.json` / `settings.json` / perfil activo de Longshot).
4. **Abre Longshot Launcher (el port, no la partida)** con el archivo ya vinculado para que **solo quede construir el juego**.

---

## Opción alternativa (con doble clic)

1. Pulsa **Code → Download ZIP** (o clona el repo).
2. Descomprime y haz doble clic en **[`Instalar-ZeldaOc.bat`](Instalar-ZeldaOc.bat)**.

---

> **Nota:** Este repositorio no incluye archivos del juego (`.nup`) ni ejecutables compilados; cada usuario debe tener su propia copia de `The Legend of Zelda Ocarina of Time [0400486024DEC000][v131072].nup` en su equipo.
