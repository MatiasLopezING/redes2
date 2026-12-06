# Guion de la demo — TP3

**Regla única:** cada inciso se corre **primero en n33 y después en n34**.
El script detecta solo en qué nodo está. Si algo queda colgado:
`bash /media/sf_tpi/tp3/demo/demo.sh limpiar`

```bash
D=/media/sf_tpi/tp3/demo/demo.sh
bash $D 26a          # en la terminal de n33
bash $D 26a          # en la terminal de n34
```

## Antes de la llamada

1. Abrir `tp2/topologia.imn` en CORE → **Start**
2. `sudo bash /media/sf_tpi/tp2/configs/levantar.sh` (25 nodos)
3. Abrir terminal de **n33** y de **n34**, lado a lado
4. Probar **un** inciso de punta a punta (sugerido: `27a`)
5. Dejar CORE y las dos terminales visibles al compartir pantalla

## Orden sugerido

| # | Inciso | Quién | Nodos | Dura | Wireshark |
|---|---|---|---|---|---|
| 1 | `26a` | Lautaro | 33 → 34 | — | — |
| 2 | `26b1` `26b2` | Lautaro | 33 → 34 | — | — |
| 3 | `26c1` | Lautaro | solo 34 | — | **sí** · `udp \|\| icmp` |
| 4 | `26c2` | Lautaro | solo 33 | — | — |
| 5 | `26c3` | Lautaro | 33 → 34 | — | — |
| 6 | `26d` | Lautaro | 33 → 34 | — | **sí** · `udp.port == 8000` |
| 7 | `27a` | Matías | 33 → 34 | — | **sí** · `tcp.port == 8000` |
| 8 | `27b1` `27b2` | Matías | 33 → 34 | — | — |
| 9 | `27c` | David | solo 34 | — | — |
| 10 | `27d` | David | **34 → 33** ⚠ | — | — |
| 11 | `27e1` `27e2` | David | 33 → 34 | — | — |
| 12 | `27e3` | David | 33 → 34 | **~60 s** | — |
| 13 | `27f` | David | 33 → 34 | — | — |
| 14 | `27g` | Matías | 33 → 34 | **~30 s** | **sí** · `tcp.analysis.zero_window \|\| tcp.analysis.window_update` |
| 15 | `27h` | Matías | 33 → 34 | — | **sí** · `tcp.analysis.flags` |

⚠ **En `27d` los roles se dan vuelta:** el servidor es n34 (tiene el `inetd`)
y el cliente es n33. Hay que correr `27c` antes.

## Los dos que tardan

- **`27e3`** — mide el 2MSL. Son **60 s de silencio**, y ese silencio *es* el
  resultado. Avisarlo antes de que arranque: *"ahora va a esperar un minuto,
  eso es lo que estamos midiendo"*. Buen momento para explicar por qué no se
  puede leer de `tcp_fin_timeout`.
- **`27g`** — la transferencia tarda ~30 s **porque la frena el receptor**.
  Ese es el punto del inciso: lo que limita no es el enlace.

## Dónde arrancar Wireshark

En el canvas de CORE, **botón derecho sobre el nodo → Wireshark → eth0**.
No buscar la interfaz `veth…` a mano: el nombre cambia en cada sesión.
El script frena solo y espera un Enter cuando hace falta capturar.

## Si algo sale mal

| Síntoma | Qué hacer |
|---|---|
| Un inciso queda colgado | `Ctrl+C`, después `bash $D limpiar` |
| "Address already in use" | `bash $D limpiar` y repetir |
| La transferencia va rarísimo de lenta | Quedó un `netem`: `bash $D limpiar` |
| `27d` no captura nada | Falta correr `27c` primero |
| No existe `/media/sf_tpi` | La carpeta compartida no está montada: reiniciar la VM |

## Lo que no está hecho, por si pregunta

El punto **26** tiene todas las pruebas corriendo, pero en el informe las
secciones **26.b, 26.c y 26.d** están con las figuras y sin el texto de
análisis. Y las **conclusiones generales** del TP están sin escribir.
Mejor decirlo de entrada que que lo encuentre él.
