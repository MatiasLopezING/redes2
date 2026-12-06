# TP3 — Capa de Transporte

**Redes de Datos II — Ing. en Computación — UNLP**

| Integrante | Legajo |
|---|---|
| Matías Lopez | 02670/0 |
| Juan David Alvarez | 03100/2 |
| Lautaro Nahuel Lopes | 02978/9 |

---

## Entorno

Se trabaja sobre la **misma topología del TP2** (Figura 8 del enunciado):
spine1, spine2, leaf1–4 y los hosts n33, n34 y n35.

```bash
# 1. Abrir ../tp2/topologia.imn en CORE y presionar Start
# 2. Configurar los 25 nodos:
sudo bash ../tp2/configs/levantar.sh
```

Direccionamiento: ver `../tp2/direccionamiento.md`.
Programas utilizados: ver `src/README.md`.

---

# Punto 26 — UDP

## 26.a — Programas de envío y recepción

Descripción de los programas
Para realizar la transferencia de archivos mediante UDP se desarrollaron dos programas en Python: un cliente emisor (udp_send.py) y un servidor receptor (udp_recv.py).

**Programa emisor — udp_send.py**
El programa emisor recibe como argumentos la dirección IP del nodo destino, el puerto UDP y la ruta del archivo que se desea transmitir.
Inicialmente, abre el archivo en modo lectura binaria. Luego, lee su contenido en bloques de hasta 1024 bytes y envía cada bloque mediante la función `sendto()` de un socket UDP IPv4.
Al finalizar la lectura del archivo, el cliente envía un datagrama vacío para indicar que no quedan más datos por transmitir.

**Programa receptor — udp_recv.py**
El programa receptor recibe como argumentos el puerto UDP en el que debe escuchar y la ruta del archivo de salida.
Crea un socket UDP IPv4 y lo asocia al puerto especificado mediante `bind()`. Una vez iniciado, permanece esperando datagramas utilizando `recvfrom()`.
Cada datagrama recibido se escribe en el archivo de salida. Cuando recibe un datagrama vacío, interpreta que la transferencia ha finalizado, cierra el archivo y termina la recepción.

**Criterio de fin de archivo**

UDP no proporciona un mecanismo propio para indicar el fin de una transferencia de archivo. Por este motivo, se implementó un criterio de finalización a nivel de aplicación.
El cliente envía un datagrama de longitud cero cuando termina de leer el archivo. El servidor identifica este datagrama porque su contenido es una cadena de bytes vacía (b'') y lo interpreta como una señal de fin de archivo.
De esta manera, el receptor puede distinguir entre los datagramas que contienen datos y el datagrama especial que indica la finalización de la transferencia.
Este mecanismo permite delimitar el archivo recibido, aunque no incorpora por sí mismo mecanismos de confirmación, retransmisión o control de pérdida de datagramas.

![](capturas/)

*Figura 1. Archivo de prueba generado en el nodo n34 y cálculo de su hash SHA-256.*
*Figura 2. Envío del archivo desde n34 y recepción de los datagramas UDP en n33.*
*Figura 3. Verificación del contenido y de la integridad del archivo recibido mediante SHA-256.*

## 26.b — Interacción con netcat

> _Mostrar las dos direcciones: nuestro cliente contra `nc -u -l`, y `nc -u` contra nuestro servidor._

![](capturas/)
*Figura X. Ejecución del programa receptor Python en n33.*
*Figura X. Transmisión del archivo desde n34 mediante netcat utilizando UDP.*
*Figura X. Verificación del archivo recibido y comparación de su hash SHA-256.*

## 26.c — Envío sin servidor corriendo, estados y pérdida

> _Qué notifica el stack (ICMP Port Unreachable 3/3). Comparar `ss -u -a` con y sin netcat.
> Qué pasa al agregar pérdida a un enlace._

![](capturas/)

## 26.d — Captura: formato del datagrama UDP

> _Los 4 campos del encabezado UDP y su encapsulación en IP._

![](capturas/)

---

# Punto 27 — TCP

## 27.a — Programas de envío y recepción

Se programaron dos aplicaciones en **Python 3** sobre la API de sockets
(`socket.AF_INET`, `socket.SOCK_STREAM`), sin dependencias externas:
`src/tcp_send.py` (cliente, corre en **n34**) y `src/tcp_recv.py`
(servidor, corre en **n33**).

**Emisor** — `connect()` al par `(IP, puerto)`, lee el archivo en bloques de
4096 B y los entrega con `sendall()`, que garantiza que se escriban todos los
bytes. Al terminar llama a **`shutdown(SHUT_WR)`**: envía el **FIN** y deja la
conexión en *medio cierre*, con este extremo ya sin transmitir pero todavía
capaz de recibir.

**Receptor** — `bind()` + `listen()` + `accept()`, y lee con `recv()` hasta que
devuelve una secuencia vacía. **Ese `recv()` vacío es la señal del FIN**: no hace
falta ningún marcador de fin de archivo a nivel aplicación, porque TCP es un
flujo con cierre explícito. (Contrasta con UDP, donde sí hubo que inventarlo:
ver punto 26.a.)

Se usa `SO_REUSEADDR` para poder relanzar el servidor sin esperar el `TIME_WAIT`
de la conexión anterior.

**Verificación:** se transfirió un archivo de 200 KB de n34 a n33 y se comparó
con `md5sum` en ambos extremos.

![](capturas/)

## 27.a.bis — Observaciones sobre la captura

En Wireshark se distinguen las tres fases de la sesión:

| Fase | Segmentos | Flags |
|---|---|---|
| Establecimiento | 3 | `SYN` · `SYN,ACK` · `ACK` |
| Transferencia | N | `PSH,ACK` del emisor · `ACK` del receptor |
| Cierre | 3 o 4 | `FIN,ACK` · (`ACK`) · `FIN,ACK` · `ACK` |

El cierre se ve en **3 segmentos** cuando el receptor, que no tiene más datos
que enviar, combina su `ACK` con su propio `FIN` en el mismo segmento. Son
igualmente **4 acciones**: TCP es full-duplex y cada sentido se cierra por
separado.

## 27.b — Interacción con netcat

Se verificó la interoperabilidad **en las dos direcciones**:

| Emisor | Receptor | Comando del receptor |
|---|---|---|
| `tcp_send.py` (n34) | **netcat** (n33) | `nc -N -l 8000 > /tmp/file-nc` |
| **netcat** (n34) | `tcp_recv.py` (n33) | `cat /tmp/file-in \| nc -N 16.0.5.130 8000` |

En los dos casos el archivo llegó íntegro (`md5sum` coincidente).

**Por qué interoperan:** ninguno de los dos programas define un protocolo de
aplicación propio — los dos escriben y leen un **flujo de bytes TCP puro**, así
que son intercambiables. El único detalle que hay que respetar es **quién cierra
y cuándo**: `tcp_send.py` llama a `shutdown(SHUT_WR)` y `nc -N` cierra la mitad
de escritura al terminar su entrada. Ambos producen el mismo **FIN**, que es lo
que hace que el receptor sepa que el archivo terminó. Sin ese FIN el receptor
quedaría bloqueado en `recv()` indefinidamente.

![](capturas/)

## 27.c — Servicios extra en n34 (echo, discard)

`inetd` (Internet Super-Server o super daemon) es un demonio de Linux que escucha en múltiples puertos TCP y UDP al mismo tiempo en lugar de tener un proceso separado por cada servicio. Cuando llega una conexión, `inetd` la atiende directamente (si es un servicio interno simple como echo, discard o daytime) o lanza el programa correspondiente bajo demanda.

Debemos instalarlo desde la consola de la VM: 
```bash
sudo apt update && sudo apt install openbsd-inetd
```
Para configurar los servicios del demonio, debemos crear un archivo `inetd.conf` para habilitar los servicios internos echo (puerto 7), discard (puerto 9) y daytime (puerto 13) tanto en TCP (stream) como en UDP (dgram):
```bash
cat << 'EOF' > /tmp/inetd.conf
echo     stream  tcp  nowait  root  internal
echo     dgram   udp  wait    root  internal
discard  stream  tcp  nowait  root  internal
discard  dgram   udp  wait    root  internal
daytime  stream  tcp  nowait  root  internal
daytime  dgram   udp  wait    root  internal
EOF
```
Ejecutamos el demonio pasandole el archivo y comprobamos su funcinamiento: 
```bash
inetd /tmp/inetd.conf
#Comprobamos
ss -atunp
```
![](capturas/)

## 27.d — Conexión desde n33 a discard y echo

>`echo` y `discard` son dos servicios de red clásicos y minimalistas definidos en los primeros estándares de Internet (RFCs) específicamente para hacer pruebas, diagnóstico y depuración de redes, tanto sobre TCP como sobre UDP. Por ser tan simples, vienen integrados directamente dentro de `inetd` sin necesitar programas externos.

Una vez que tengamos al demonio corriendo en n34 vamos a iniciar las pruebas mandando datos desde n33.

Mediante tcpdump ponemos a n34 a escuchar el trafico de la interfaz eth0 puerto 9 (conexion al servicio discard): 
```bash
tcpdump -l -i eth0 -n tcp port 9
```
Eviamos datos desde n33: 
```bash
echo "Hola discard" | nc -N 16.0.0.10 9
```
Conexion al servicio echo (puerto 7), iniciamos la captura en n34:
```bash
tcpdump -l -i eth0 -n tcp port 7
```
Enviamos datos desde n33: 
```bash
echo "Hola echo" | nc -N 16.0.0.10 7
```
### Conclusiones — Servicios `discard` y `echo` sobre TCP 

#### 1. Cantidad de segmentos
* **Servicio `discard` (puerto 9) — 8 segmentos en total:**
  * 3 segmentos de apertura (*3-way handshake*: `SYN`, `SYN/ACK`, `ACK`).
  * 2 segmentos de transferencia: 1 de datos desde `n33` hacia `n34` (`length 13`) y 1 `ACK` de confirmación. El servidor descarta los datos y no envía respuesta de aplicación.
  * 3 segmentos de cierre: `n33` envía `FIN/ACK`, `n34` agrupa su confirmación y su propio cierre en un único `FIN/ACK` (*piggybacking*), y `n33` cierra con el `ACK` final.
* **Servicio `echo` (puerto 7) — 10 segmentos en total:**
  * Mismos 3 segmentos de apertura y 3 de cierre que en `discard`.
  * 4 segmentos de transferencia (2 más que en `discard`): `n33` envía los datos (`length 10`), `n34` responde `ACK`, luego `n34` devuelve los mismos 10 bytes en un segmento de datos propio (`PSH/ACK`, `length 10`) y `n33` confirma con su `ACK`.

#### 2. Flags utilizados
* **`[S]` (`SYN`):** Inicio de la conexión por parte del cliente (`n33`).
* **`[S.]` (`SYN, ACK`):** Aceptación y confirmación del servidor (`n34`).
* **`[.]` (`ACK`):** Confirmaciones puras sin datos (`length 0`).
* **`[P.]` (`PSH, ACK`):** Segmentos que transportan carga útil de aplicación (`length 13` en `discard`, `length 10` en `echo`).
* **`[F.]` (`FIN, ACK`):** Cierre ordenado de cada extremo.

#### 3. Opciones extra en los encabezados TCP
* **En la apertura (`SYN` y `SYN, ACK`):** Se negocian `mss 1460` (tamaño máximo de segmento útil), `sackOK` (habilita *Selective Acknowledgments*), `TS val / ecr` (*Timestamps* para calcular el RTT), `wscale 7` (factor de escala de ventana de $2^7 = 128$) y `nop` (relleno de alineación).
* **En el resto de la conexión:** Todos los segmentos posteriores llevan únicamente `[nop, nop, TS val ..., ecr ...]` (12 bytes extra de encabezado).
![](capturas/)

## 27.e — Estados: SYN_SENT, TIME_WAIT, FIN_WAIT2

**SYN_SENT**: Es un estado de APERTURA del lado del Cliente. Cuando el Cliente intenta iniciar conexion con el Servidor manda un Flag SYN y se queda esperando en el estado **SYN_SENT** a que el Servidor le responda con un **SYN, ACK**.

Para poder ver estos estados usaremos los servicios `nc (netcat)` es una herramienta de línea de comandos que permite abrir conexiones TCP o UDP directamente desde la terminal. Lo que hace es conectar un socket de red con el teclado y pantalla (entrada y salida estándar), todo lo que escribís en un host Cliente (n34) sale por la red, y todo lo que llega por la red se imprime en la consola del servidor (n33).

Abrimos la terminal n33 (Servidor) y ejecutamos: 
```bash
iptables -A INPUT -p tcp --dport 8000 -j DROP 
```
con esto bloquemos los paquetes entrantes al puerto 8000

En n34 iniciamos una conexion con nc en segundo plano
```bash 
nc 16.0.5.130 8000 &
```
La consola devuelve un numero de proceso y se queda intentando crear la conexion en estado **SYN_SENT**, para poder verlo ejecutamos: 
```bash 
ss -tan | grep 8000
```
Una vez probado debemos quitar el bloque y volver a la normalidad: 
```bash
# En n33:
iptables -D INPUT -p tcp --dport 8000 -j DROP

# En n34:
killall nc
```
**FIN_WAIT_2**: Es un estado del lado del Cliente. Cuando el Cliente cierra la conexion tcp manda el flag **FIN** pasa al estado de **FIN_WAIT_2** esperando el **FIN** del Servidor.
Para poder ver el estado necesitamos que el Servidor (n34) demore al menos 60 seg en enviar su **FIN** para cerrar la conexion, para esto ejecutamos: 

En n33: 
```bash 
python3 -c 'import socket, time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("",8000)); s.listen(1); c,_=s.accept(); print(c.recv(1024)); time.sleep(60)'
```

En n34, ejecutamos de prueba: 
```bash
echo "Hola" | nc -N 16.0.5.130 8000 &
```
y ahora antes de que pasen los 60 seg, ejecutamos seguidamente: 
```bash 
ss -tan | grep 8000
```
La consola nos mostrara el estado **FIN_WAIT_2**

**TIME_WAIT**:  Es un estado del lado del Cliente. El Cliente ya mando **FIN** y el **ACK** para cerrar la conexion, pero mantiene el Socket retenido un tiempo 2MSL (Maximum Segment Lifetime) que usualmente para SO Linux es de 60 segundos. 

Si el último **ACK** que mando el Cliente (n34) se pierde en la red, el otro lado, el Servidor (n33) va a retransmitir su **FIN**; como todavía está en **TIME_WAIT**, podra volver a responderle **ACK**.

Para probarlo usamos los archivos del inciso 27a) 

En n34, creamos un archivo de texto: 
```bash
echo "Mensaje desde n34 a n33 probando TCP" > /tmp/file-in
```
Luego, en n33: 
```bash
python3 /ruta/a/tcp_recv.py 8000 /tmp/file-out
```
Ahora enviamos el archivo desde n34: 
```bash
python3 /ruta/a/tcp_send.py 16.0.5.130 8000 /tmp/file-in
```
Ahora antes de que cierre la conexion (antes de los 60 seg), ejecutamos: 
```bash
ss -tan | grep 8000
```
Con esto veremos el estado **TIME_WAIT**

### Conclusiones — Cierre de conexión TCP

* **Estado del cierre activo:** El extremo que inicia el cierre activo queda en estado **`TIME_WAIT`** durante `2MSL` (en Linux este valor está fijado en **60 segundos** por el kernel) antes de liberar definitivamente el socket.
* **Cantidad de segmentos:** Un cierre ordenado estándar se completa en **4 segmentos** (*4-way handshake*: `FIN` → `ACK` → `FIN` → `ACK`).
* **Otras variantes de cierre:**
  * **En 3 segmentos:** El receptor del primer `FIN` no tiene más datos pendientes y agrupa su confirmación y su cierre en un único segmento (`FIN, ACK`).
  * **Cierre simultáneo:** Ambos extremos envían `FIN` al mismo tiempo, pasando por el estado `CLOSING` antes de `TIME_WAIT`.
  * **Cierre abrupto (abortivo):** Uno de los extremos envía un segmento con el flag **`RST`**, destruyendo la conexión inmediatamente sin pasar por `TIME_WAIT`.
![](capturas/)

## 27.f — Conexión a un puerto sin proceso escuchando

Para probar esto vamos a hacer lo siguiente, usaremos `tcpdump`, es un analizador de paquetes (sniffer) por línea de comandos para Linux. Cumple exactamente la misma función que Wireshark, pero directo en la terminal y sin interfaz gráfica: captura y te muestra en tiempo real los encabezados de los paquetes que entran y salen por una placa de red.

En el Servidor n33, elegimos un puerto que seguro este libre:
```bash
tcpdump -i eth0 -n tcp port 9999
```
`-i eth0`: indica la interfaz de red sobre la que va a escuchar.

`-n`: desactiva la resolución de nombres. Hace que muestre las direcciones IP y los puertos en números, por ejemplo 16.0.5.130:9999

`tcp port 9999`: es el filtro de captura.

Ahora en n34 intentamos abrir una conexion en ese puerto: 
```bash 
nc -v 16.0.5.130 9999
```
nc se cierra en el acto devolviendo `nc: connect to 16.0.5.130 port 9999 (tcp) failed: Connection refused`

En n33 observamos (luego de presionar Crtl + C) la salida de `tcpdump` en n33. Veremos exactamente dos paquetes:

`16.0.0.10.<puerto_efímero> > 16.0.5.130.9999: Flags [S]` → el SYN enviado por n34.

`16.0.5.130.9999 > 16.0.0.10.<puerto_efímero>: Flags [R.]` → la respuesta RST, ACK de n33.

### Conclusiones — Conexión a un puerto cerrado

* **Notificación de TCP:** Al recibir un segmento `SYN` en un puerto donde no hay ningún proceso en estado `LISTEN`, el stack TCP del host destino responde de forma inmediata y activa con un segmento que lleva los flags **`RST, ACK`** (mostrado como `[R.]` en `tcpdump`).
* **Significado de los flags:** El `ACK` acusa recibo del `SYN` recibido (`ack = seq + 1`) y el `RST` (*Reset*) ordena abortar el intento de conexión al instante, sin iniciar el *3-way handshake* ni dejar el socket en espera.
* **Efecto en el cliente:** Al recibir el `RST, ACK`, el sistema operativo del cliente cierra el socket inmediatamente y le devuelve a la aplicación el error **`Connection refused`**.
![](capturas/)
## 27.g — Activación del control de flujo

Para forzar el control de flujo se corrió el receptor en modo `--lento`, que
combina dos cosas: un buffer de recepción reducido
(`setsockopt(SO_RCVBUF, 2048)`, que el kernel redondea a **4096 B**) y una
demora entre lecturas, dejando un consumo efectivo de **~10 KB/s**. El emisor,
en cambio, transmite a la velocidad del enlace.

**Secuencia observada en la captura:**

1. Los ACK de n33 anuncian una ventana **decreciente**: `Win=4096 → 3072 → 2048 → 1024`.
2. Aparece **`[TCP ZeroWindow]`**: n33 anuncia `Win=0`, su buffer está lleno.
3. n34 **detiene la transmisión** y envía **`[TCP ZeroWindowProbe]`**: segmentos
   de 1 byte que preguntan periódicamente si se liberó espacio. Existen para
   evitar un *deadlock*: si el emisor esperara pasivamente y el ACK que reabre
   la ventana se perdiera, la conexión quedaría trabada para siempre.
4. Cuando la aplicación lee, n33 envía **`[TCP Window Update]`** con `Win>0` y
   la transferencia se reanuda.
5. El ciclo se repite durante toda la transferencia.

**Medición:** con la ventana del receptor en 4096 B, el ritmo efectivo quedó
fijado en **10,0 KB/s** — exactamente la velocidad a la que la aplicación
consume. El emisor no manda más rápido aunque pueda.

**Observación:** el control de flujo frena al **TCP** del emisor, no
inmediatamente a la aplicación. Mientras haya lugar en el buffer de envío del
socket (`SO_SNDBUF`, del orden de los MB), `sendall()` retorna enseguida y los
bytes quedan encolados en el kernel. Recién cuando ese buffer se llena la
aplicación se bloquea: en una prueba con 3 MB, `sendall()` quedó bloqueado
**61,8 s** tras haber colocado ~2,1 MB.

![](capturas/)

## 27.h — Pérdida en un enlace

Se agregó **5 % de pérdida** a un enlace del camino n34→n33 (en CORE: botón
derecho sobre el enlace → *Configure* → *loss*; equivale a
`tc qdisc add dev ethX root netem loss 5%`) y se repitió la transferencia con
el receptor en modo normal.

**Qué se activa: el CONTROL DE CONGESTIÓN**, no el de flujo.

El receptor consume a toda velocidad, así que su ventana (`rwnd`) nunca se
achica. Lo que cambia es que se pierden segmentos, y el emisor lo detecta de
dos maneras:

| Evento | Cómo lo detecta | Reacción |
|---|---|---|
| **3 ACK duplicados** | el receptor repite el mismo ACK | **Fast Retransmit** + Fast Recovery: `ssthresh = cwnd/2`, `cwnd = ssthresh` |
| **Timeout (RTO)** | no llega ningún ACK | `ssthresh = cwnd/2`, **`cwnd = 1`** y vuelve a Slow Start |

**En la captura se observan:** `[TCP Retransmission]`,
`[TCP Fast Retransmission]`, `[TCP Dup ACK]` y `[TCP Out-Of-Order]`.
El gráfico *Time Sequence (Stevens)* muestra los tramos planos donde la ventana
de congestión se derrumba y vuelve a crecer.

**El archivo llega íntegro igual:** TCP se recupera solo retransmitiendo desde
el primer byte no reconocido. La pérdida se paga en **tiempo**, no en datos.

### Resumen: los dos controles

| | Control de **FLUJO** (27.g) | Control de **CONGESTIÓN** (27.h) |
|---|---|---|
| Protege a | el **receptor** (su buffer) | la **red** (routers y enlaces) |
| Variable | `rwnd` | `cwnd` |
| Quién la fija | el receptor, **explícitamente** en el campo Window | el emisor, **por inferencia** |
| Se dispara con | una aplicación que no lee | pérdidas: timeout o 3 ACK duplicados |
| Alcance | extremo a extremo, 2 equipos | toda la red, muchos flujos |

El emisor transmite como máximo **`min(cwnd, rwnd)`** bytes sin confirmar: en
27.g el que limita es `rwnd`, en 27.h es `cwnd`.

![](capturas/)

---

# Conclusiones

> _A completar._
