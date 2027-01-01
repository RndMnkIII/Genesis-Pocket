# Genesis con Analogizer

[English](Analogizer.md) · **Español**

Todo se ajusta en [Analogizer Toolbox](https://github.com/RndMnkIII/AnalogizerToolbox), versión 1.1.0 o posterior para las opciones marcadas como nuevas.
Escribe `Assets/analogizer/common/analogizer.bin`, que este core lee al arrancar.

## 480 líneas (nuevo)

*SETUP → Lines on TV*, para RGBS, RGsB e YPbPr. **NATIVE** es la imagen propia del juego, como antes.

| Ajuste | Salida del adaptador |
| --- | --- |
| 480i | 15,73 kHz, 59,92 Hz |
| 480p | 31,46 kHz, 59,92 Hz |
| 576i (juegos a 50 Hz) | 15,53 kHz, 49,70 Hz |
| 576p (juegos a 50 Hz) | 31,06 kHz, 49,70 Hz |

- El juego y su reloj no cambian: la salida sigue el cuadro del juego.
- Va más o menos una línea por detrás del juego; no hay buffer de cuadro.
- 480p y 576p son 31 kHz y pueden dañar un CRT que solo admita 15 kHz.
- 480i o 576i depende de la velocidad del juego: los de 50 Hz salen en 576i o 576p.
- Los juegos con modo entrelazado propio (los dos jugadores de Sonic 2) lo sacan tal cual con 480i.
- Virtua Racing (el bitstream SVP) no tiene sitio para esto y saca siempre su imagen nativa.

## Mandos PlayStation y N64 (nuevo)

| | PlayStation | N64 |
| --- | --- | --- |
| D-pad | cruceta, stick izquierdo* | cruceta, stick |
| A | □ | A |
| B | ✕ | C ↓ |
| C | ○ | C → |
| X | L1 | B |
| Y | △ | C ← |
| Z | R1 | C ↑ |
| Mode | Select | Z |
| Start | Start | Start |

\* Con *PlayStation analog*.

- N64: hasta cuatro mandos; los jugadores 3 y 4, con la asignación *Ports 1-4 to P1-P4*. PlayStation: dos mandos, con el interruptor A/B del adaptador en B.
- El lector de PlayStation (`src/fpga/analogizer/anz_psx.sv`) es nuevo, escrito para esto bajo GPL.

## Qué se ha comprobado

En simulación: cada punto de cada modo contra el del juego, las anchuras y frecuencias del sincronismo, y los dos
tipos de mando en las patillas del cartucho. GitHub Actions compila el core y rechaza un bitstream que no cumpla
tiempos. **Nada de esto se ha probado aún en una Pocket, una tele ni con mandos reales.**
