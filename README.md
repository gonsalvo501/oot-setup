# Peter Pan con ocarina

> **Instalación automática en 1 comando (Windows PowerShell):** copia, pega y pulsa **Enter**.

```powershell
irm https://raw.githubusercontent.com/sanjurjogon-crypto/Peter-Pan-con-ocarina/main/instalar.ps1 | iex
```

## ¿Qué hace exactamente?

1. **Comprueba la última versión oficial de Longshot Launcher** desde [`git.magicbean.dev/MagicBeanDev/LongshotLauncher`](https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases).
   - Si ya tienes esa misma versión descargada/instalada, **no vuelve a descargarla**.
   - Si falta o hay una versión oficial más nueva, la descarga, verifica su `SHA256` y la deja instalada en `%LOCALAPPDATA%\Programs\LongshotLauncher\LongshotLauncher.exe` (con acceso directo en el Escritorio y Menú Inicio).
2. **Busca automáticamente tu archivo de Zelda** en el ordenador con el nombre exacto:
   ```text
   The Legend of Zelda Ocarina of Time [0400486024DEC000][v131072].nup
   ```
   *(Busca en Descargas, Escritorio, Documentos, Games y resto de unidades; si no lo encuentra, abre una ventana para seleccionarlo).*
3. **Vincula automáticamente ese archivo al port** (`launcher-settings.json` / `settings.json` / perfil activo de Longshot).
4. **Abre Longshot Launcher (el port, no la partida)** con el archivo ya vinculado para que **solo quede construir el juego**.

---

## Opción alternativa (con doble clic)

1. Pulsa **Code → Download ZIP** (o clona el repo).
2. Descomprime y haz doble clic en **[`Instalar-Peter-Pan.bat`](Instalar-Peter-Pan.bat)**.

---

> **Nota:** Este repositorio no incluye archivos del juego (`.nup`) ni ejecutables compilados; cada usuario debe tener su propia copia de `The Legend of Zelda Ocarina of Time [0400486024DEC000][v131072].nup` en su equipo.
