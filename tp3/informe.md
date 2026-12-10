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

**Descripción de los programas**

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

![](capturas/Ejercicio26a_foto1_transferencia.png)
*Figura 1. Transferencia de archivo desde n34 a n33 y verificación con hash SHA-256.*

![](capturas/Ejercicio26a_foto2_trafico.png)
*Figura 2. Captura del tráfico en la interfaz de emisor n34(izquierda) y receptor n33(derecha).*

## 26.b — Interacción con netcat

Se verificó la interoperabilidad de los programas desarrollados con la herramienta netcat, realizando pruebas en ambos sentidos: utilizando netcat como emisor y como receptor.

En la primera prueba, se utilizó netcat como cliente en n34 para hacer la transferencia(`nc -u`) hacia el servidor Python(`udp_recv.py`) ejecutándose en n33:

```bash
# en n33
python3 $SRC/udp_recv.py 8000 /tmp/file-out
# en n34
cat /tmp/file-in | nc -u 16.0.5.130 8000
```


En la segunda prueba se invirtieron los roles: el receptor fue netcat(`nc -u -l`), mientras que el emisor fue el programa Python (`udp_send.py`).

```bash
# en n33
nc -u -l 8000 > /tmp/file-out
# en n34
phyton3 $SRC/udp_send.py 16.0.5.130 8000 /tmp/file-in
```


En ambos casos, el archivo recibido se comparó con el original mediante el cálculo del hash SHA-256. Los valores coincidentes permitieron verificar que, durante las pruebas realizadas, el contenido recibido fue idéntico al enviado.

**Interoperabilidad**: La comunicación fue posible porque tanto los programas desarrollados como netcat utilizan sockets UDP y transmiten los datos como carga útil de los datagramas, sin requerir un formato de aplicación particular para estas pruebas. Por lo tanto, cualquiera de las herramientas puede actuar como emisor o receptor, siempre que se utilicen la dirección IP y el puerto correspondientes.

Es importante destacar que UDP no establece una conexión ni dispone de un mecanismo propio para indicar que una transmisión terminó. Por este motivo, mientras que el programa Python utiliza un datagrama vacío como marca de fin de archivo, netcat no incorpora automáticamente ese mismo criterio. En las pruebas con netcat fue necesario finalizar el proceso manualmente una vez realizada la transferencia.

![](capturas/Ejercicio26b_foto3_envio-nc.png)
*Figura 3. Envío con netcat(`nc -u`) contra nuestro servidor(`udp_recv.py`) y verificación con hash coincidentes.*

![](capturas/Ejercicio26b_foto4_recepcion-nc.png)
*Figura 4. Envío con nuestro cliente(`udp_send.py`) contra netcat(`nc -u -l`) y verificación con hash coincidentes.*

## 26.c — Envío sin servidor corriendo, estados y pérdida

**Envío sin un servidor escuchando**

Se intentó enviar un archivo desde n34 hacia el puerto UDP 8000 de n33 sin que hubiera previamente un proceso receptor asociado a dicho puerto.

A diferencia de TCP, UDP no necesita establecer una conexión antes de transmitir datos. Por lo tanto, el emisor puede enviar datagramas incluso cuando no existe una aplicación escuchando en el puerto de destino. El envío puede completarse localmente sin que el programa emisor reciba una notificación inmediata del problema.

Sin embargo, cuando el datagrama llega al destino y el sistema operativo comprueba que no existe un socket asociado al puerto UDP indicado, puede responder con un mensaje **ICMP de tipo Destination Unreachable, código Port Unreachable**.

Esto fue lo observado en la figura 5: n34 transmitió los datagramas UDP hacia n33 y el sistema operativo de este último respondió con un mensaje **ICMP Port Unreachable**. De esta manera, el stack de red notificó que no había ninguna aplicación escuchando en el puerto de destino.

Esta situación permite diferenciar el comportamiento de UDP respecto de TCP. En TCP, intentar establecer una conexión contra un puerto cerrado normalmente provoca una respuesta RST, que genera el error **Connection refused** en el cliente. En UDP, en cambio, no existe un establecimiento de conexión y la notificación del puerto cerrado se realiza mediante ICMP, es decir, a nivel capa de red.

![](capturas/Ejercicio26c_foto5_envio-sin-escucha.png)
*Figura 5. Envío desde n34 a n33 sin servidor escuchando(izquierda) y recepción de mensaje `ICMP Port Unreachable`(derecha), indicando que el sistema operativo del destino notificó que no hay una aplicación asociada a ese puerto.*

**Estados observados con `ss`**

Luego se hizo una comparación de los estados que muestra `ss` al utilizar los programas
desarrollados y al utilizar netcat. Se levantó un receptor de cada tipo sobre el
puerto 8000 y se consultó la tabla de sockets:

```bash
# con nuestro receptor
python3 udp_recv.py 8000 /tmp/file-out &
ss -u -a -n | grep 8000

# con netcat
nc -u -l 8000 > /dev/null &
ss -u -a -n | grep 8000
```

En ambos casos el socket aparece en estado **`UNCONN`**, sin ninguna otra
información de estado. El resultado es el mismo porque UDP **no mantiene estados
de conexión**: lo único que existe es un socket asociado a un puerto.

La diferencia con TCP es inmediata. Un receptor TCP sobre el mismo puerto figura
en `LISTEN`, y durante una conexión aparecen `ESTAB`, `FIN-WAIT-2`, `CLOSE-WAIT` o
`TIME-WAIT` según la fase, tal como se analiza en el inciso 27.e. Esa máquina de
estados es consecuencia directa de que TCP sea orientado a la conexión.

**Efecto de introducir pérdida en el enlace**

Por último, se incorporó pérdida artificial de paquetes en la interfaz eth0 de n34 para analizar cómo afecta al envío UDP. Para ello se utilizó tc con la disciplina de cola netem, que permite emular condiciones de red como retardo, pérdida y duplicación de paquetes.

```bash
sudo tc qdisc add dev eth0 root netem loss 30%
```

La configuración introduce una probabilidad de pérdida del 30 % sobre los paquetes que salen por dicha interfaz. Luego se repitió la transferencia del archivo desde n34 hacia n33.

A diferencia de TCP, UDP no cuenta con mecanismos propios de confirmación ni retransmisión. Por lo tanto, cuando un datagrama se pierde durante el recorrido, el protocolo no realiza automáticamente un nuevo envío. El receptor simplemente no recibe los datos correspondientes a ese datagrama.

Esto puede provocar que el archivo recibido tenga un tamaño menor o que su contenido sea diferente al original. También puede perderse el datagrama vacío utilizado por nuestro programa como indicador de fin de archivo, lo que impediría que el receptor detecte la finalización de la transferencia y termine normalmente.

La figura 6 permite observar la pérdida de paquetes mediante la cantidad de bytes enviados y recibidos. La principal diferencia respecto de una transmisión sin pérdida es que algunos datagramas enviados por n34 no llegan a n33. Esto evidencia que UDP no garantiza la entrega de los datos ni recupera por sí mismo los paquetes perdidos.


![](capturas/Ejercicio26c_foto6_tranferencia-con-perdida.png)
*Figura 6. Transferencia de archivo agregando pérdida en el enlace eth0 de n34.*

## 26.d — Captura: formato del datagrama UDP

Para analizar el formato de los datagramas UDP y su encapsulamiento en IP se capturó el tráfico generado durante las pruebas anteriores. En particular, se examinó un datagrama UDP enviado desde n34 hacia n33, identificando los campos de sus encabezados mediante el analizador de paquetes.

UDP se encuentra en la capa de transporte y sus datos se encapsulan dentro de un paquete IP. En este caso, al utilizar IPv4, el campo Protocol del encabezado IP toma el valor 17, que identifica al protocolo UDP.

El datagrama UDP está compuesto por un encabezado de 8 bytes y una carga útil (payload) de longitud variable. El encabezado contiene cuatro campos de 16 bits cada uno:

|Campo|Tamaño|Descripción|
|---|---|---|
|Puerto de origen (Source Port)|16 bits|Identifica el puerto del proceso emisor.|
|Puerto de destino (Destination Port)|16 bits|Identifica el puerto de la aplicación receptora.|
|Longitud (Length)|16 bits|Indica la longitud total del datagrama UDP, incluyendo encabezado y datos.|
|Suma de comprobación (Checksum)|16 bits|Permite detectar errores en el encabezado y los datos del datagrama.|

La longitud mínima de un datagrama UDP es de 8 bytes, correspondientes únicamente al encabezado. En las transmisiones de archivos realizadas, el campo de datos contiene los bytes leídos desde el archivo de origen. En el caso particular del datagrama vacío enviado por nuestro programa para indicar el fin de la transferencia, la carga útil tiene longitud cero y el datagrama conserva igualmente su encabezado de 8 bytes.

**Encapsulamiento**

El proceso de encapsulamiento puede representarse de la siguiente manera:

1. La aplicación entrega los datos al socket UDP.

2. UDP agrega su encabezado de 8 bytes, incluyendo los puertos de origen y destino.

3. IP agrega su propio encabezado, que contiene las direcciones IP de origen y destino y el identificador del protocolo de transporte encapsulado.

4. Finalmente, el paquete IP se transmite a través de la red dentro de una trama de la capa de enlace.

Por lo tanto, desde el punto de vista de IP, el datagrama UDP completo constituye su carga útil. A su vez, desde el punto de vista de UDP, los datos de la aplicación constituyen su carga útil.

Esta estructura permite que IP se encargue del direccionamiento y del transporte del paquete entre hosts, mientras que UDP utiliza los puertos para identificar las aplicaciones que intervienen en la comunicación.


Los valores de la captura(figura 7) permiten verificar el encapsulamiento de forma directa.
Para un datagrama con 24 bytes de datos:

| Capa | Campo | Valor | Composición |
|---|---|---|---|
| UDP | Length | 32 | 24 de datos + 8 de encabezado UDP |
| IPv4 | Total Length | 52 | 32 del datagrama + 20 de encabezado IP |
| Ethernet | frame | 66 | 52 del paquete IP + 14 de la trama |

Conviene notar que el campo `Length` de UDP contabiliza **el encabezado junto con
los datos**, y no únicamente la carga útil. El datagrama vacío que señala el fin de
la transferencia aparece en la captura con `Len=0` y un tamaño de trama de 42 bytes
(14 + 20 + 8), es decir, los tres encabezados sin ningún byte de datos.

![](capturas/Ejercicio26d_foto7_datagramaUDP.png)
*Figura 7. Datagrama UDP encapsulado en IPv4. Se observan `Protocol: UDP (17)` en el
encabezado IP y los cuatro campos del encabezado UDP, con `Length: 32` para 24 bytes
de datos.*

---

# Punto 27 — TCP

## 27.a — Programas de envío y recepción

**Descripción de los programas**

Para realizar la transferencia de archivos mediante TCP se desarrollaron dos programas en Python: un cliente emisor (`tcp_send.py`) y un servidor receptor (`tcp_recv.py`). Ambos utilizan únicamente la API de sockets de la biblioteca estándar, sin dependencias externas.

**Programa emisor — tcp_send.py**

El programa emisor recibe como argumentos la dirección IP del nodo destino, el puerto TCP y la ruta del archivo que se desea transmitir. Crea un socket TCP IPv4 y establece la conexión mediante `connect()`. Luego lee el archivo en bloques de hasta 4096 bytes y los entrega con `sendall()`, que garantiza la escritura completa de cada bloque. Al finalizar invoca `shutdown(SHUT_WR)`, que envía el segmento FIN y deja la conexión en medio cierre: el extremo emisor deja de transmitir pero continúa en condiciones de recibir.

**Programa receptor — tcp_recv.py**

El programa receptor recibe como argumentos el puerto TCP en el que debe escuchar y la ruta del archivo de salida. Crea un socket TCP IPv4, lo asocia al puerto mediante `bind()`, lo pone en escucha con `listen()` y acepta la conexión entrante con `accept()`. A partir de ese momento lee con `recv()` hasta que la llamada devuelve una secuencia vacía, y escribe cada bloque en el archivo de salida. Se utiliza la opción `SO_REUSEADDR` para poder relanzar el servidor sin esperar la expiración del estado TIME_WAIT de la conexión anterior.

**Criterio de fin de archivo**

A diferencia de UDP, TCP provee un mecanismo propio para señalar el fin de la transmisión. Cuando el emisor cierra su sentido de la conexión, el receptor recibe el segmento FIN y la llamada `recv()` devuelve una secuencia vacía. Esa condición es suficiente para delimitar el archivo recibido, por lo que no fue necesario implementar una marca de finalización a nivel de aplicación como la descripta en el punto 26.a.

**Verificación**

Se transfirió un archivo de 200 000 bytes desde el nodo n34 hacia el nodo n33 y se comparó el hash SHA-256 en ambos extremos.

![](capturas/Ejercicio27a_foto1_transferencia.png)
*Figura 8. Transferencia de 200 000 bytes de n34 a n33 y verificación de integridad con SHA-256: el hash del archivo enviado y el del recibido coinciden.*

![](capturas/Ejercicio27a_foto2_handshake.png)
*Figura 9. Establecimiento de la conexión (`SYN` / `SYN,ACK` / `ACK`) y comienzo de la transferencia. Se observan las opciones negociadas en el handshake: `MSS=1460` y `SACK_PERM`.*

![](capturas/Ejercicio27a_foto3_cierre.png)
*Figura 10. Cierre de la conexión en tres segmentos: `FIN,ACK Seq=200001` del cliente, `FIN,ACK Seq=1 Ack=200002` del servidor y `ACK Ack=2` final.*

### Fases de la sesión observadas en la captura

| Fase | Segmentos | Flags |
|---|---|---|
| Establecimiento | 3 | `SYN` · `SYN,ACK` · `ACK` |
| Transferencia | 139 | `PSH,ACK` del emisor · `ACK` del receptor |
| Cierre | 3 | `FIN,ACK` · `FIN,ACK` · `ACK` |

El cierre se observa en tres segmentos porque el receptor, que no tiene más datos que enviar, combina su `ACK` con su propio `FIN` en un mismo segmento. Conceptualmente se trata de cuatro acciones: TCP es full dúplex y cada sentido de la conexión se cierra de manera independiente.

Los números de secuencia del cierre confirman que el segmento FIN consume un número de secuencia. El cliente transmitió 200 000 bytes, numerados del 1 al 200 000, y su FIN ocupa el 200 001, que el servidor reconoce con `Ack=200002`. El servidor, que no envió datos en ningún momento, mantuvo `Seq=1` durante toda la sesión; su propio FIN ocupa ese número y es reconocido con `Ack=2`.

## 27.b — Interacción con netcat

Se verificó la interoperabilidad de ambos programas con la herramienta `netcat` en los dos sentidos:

| Emisor | Receptor | Comando del receptor |
|---|---|---|
| `tcp_send.py` (n34) | `netcat` (n33) | `nc -N -l 8000 > /tmp/file-nc` |
| `netcat` (n34) | `tcp_recv.py` (n33) | `cat /tmp/file-in \| nc -N 16.0.5.130 8000` |

En ambos casos el archivo se recibió completo, con hash SHA-256 coincidente con el del archivo original.

**Justificación:** ninguno de los dos programas define un protocolo de aplicación propio; ambos escriben y leen un flujo de bytes TCP sin estructura adicional, lo que los vuelve intercambiables. La única condición que debe respetarse es el cierre del sentido de escritura: `tcp_send.py` lo realiza mediante `shutdown(SHUT_WR)` y `netcat` mediante la opción `-N`. Ambos producen el mismo segmento FIN, que es lo que permite al receptor determinar que la transferencia finalizó. Sin ese FIN, el receptor permanecería bloqueado en `recv()` de forma indefinida.

![](capturas/Ejercicio27b_foto1_nc_servidor.png)
*Figura 11. `tcp_send.py` ejecutándose en n34 contra `nc -N -l 8000` en n33. El hash del archivo recibido por netcat coincide con el original.*

![](capturas/Ejercicio27b_foto2_nc_cliente.png)
*Figura 12. `cat /tmp/file-in | nc -N` ejecutándose en n34 contra `tcp_recv.py` en n33. La interoperabilidad se verifica en ambos sentidos.*

## 27.c — Servicios extra en n34 (echo, discard)

`inetd` (Internet Super-Server o super daemon) es un demonio de Linux que escucha en múltiples puertos TCP y UDP al mismo tiempo en lugar de tener un proceso separado por cada servicio. Cuando llega una conexión, `inetd` la atiende directamente (si es un servicio interno simple como echo, discard o daytime) o lanza el programa correspondiente bajo demanda.

El binario ya viene provisto por el paquete `inetutils-inetd` incluido en la imagen de la máquina virtual, de modo que no es necesario instalar nada. Puede verificarse desde el propio nodo con:
```bash
which inetd
```
La configuración y la ejecución deben hacerse **dentro de n34**, no en la máquina virtual: cada nodo de CORE es un *network namespace* independiente, por lo que un `inetd` lanzado en la VM no quedaría escuchando en las interfaces del nodo.

El archivo de configuración se escribe en el directorio de trabajo del propio nodo (`/tmp/pycore.<id>/n34.conf`). No se utiliza `/tmp` porque ese directorio es compartido con la máquina virtual y el nodo no tiene permiso de escritura sobre él.

Para habilitar los servicios internos echo (puerto 7), discard (puerto 9) y daytime (puerto 13) tanto en TCP (stream) como en UDP (dgram):
```bash
cat << 'EOF' > inetd.conf
echo     stream  tcp  nowait  root  internal
echo     dgram   udp  wait    root  internal
discard  stream  tcp  nowait  root  internal
discard  dgram   udp  wait    root  internal
daytime  stream  tcp  nowait  root  internal
daytime  dgram   udp  wait    root  internal
EOF
```
Se ejecuta el demonio indicándole el archivo de configuración y se comprueba el resultado: 
```bash
inetd "$PWD/inetd.conf"
# Comprobamos
ss -atunp | grep -E ':7 |:9 |:13 '
```
![](capturas/Ejercicio27c_foto1_inetd.png)
*Figura 13. Configuración y puesta en marcha de `inetd` en el nodo n34. La salida de `ss -atunp` muestra los seis sockets (`echo` 7, `discard` 9 y `daytime` 13, en TCP y en UDP) atendidos por un único proceso `inetd` (`pid=60`), lo que evidencia el funcionamiento del demonio como super servidor.*

## 27.d — Conexión desde n33 a discard y echo

>`echo` y `discard` son dos servicios de red clásicos y minimalistas definidos en los primeros estándares de Internet (RFCs) específicamente para hacer pruebas, diagnóstico y depuración de redes, tanto sobre TCP como sobre UDP. Por ser tan simples, vienen integrados directamente dentro de `inetd` sin necesitar programas externos.

Con el demonio en ejecución en n34, se realizaron las pruebas enviando datos desde n33.

Mediante `tcpdump` se captura en n34 el tráfico de la interfaz `eth0` sobre el puerto 9, correspondiente al servicio `discard`: 
```bash
tcpdump -l -i eth0 -n tcp port 9
```
Desde n33 se envían los datos: 
```bash
echo "Hola discard" | nc -N 16.0.0.10 9
```
Resultado obtenido en la consola de n34: 

![](capturas/Ejercicio27d_foto1_discard.png)
*Figura 14. Servicio `discard` (puerto 9). La captura de `tcpdump` en n34 muestra los 8 segmentos de la conexión: los 3 de apertura, el segmento de datos (`length 13`) con su `ACK` --sin respuesta de aplicación, porque el servicio descarta lo que recibe-- y los 3 del cierre.*
Para el servicio `echo` (puerto 7) se repite el procedimiento, iniciando la captura en n34:
```bash
tcpdump -l -i eth0 -n tcp port 7
```
Desde n33 se envían los datos: 
```bash
echo "Hola echo" | nc -N 16.0.0.10 7
```
Resultado obtenido en la consola de n34: 

![](capturas/Ejercicio27d_foto2_echo.png)
*Figura 15. Servicio `echo` (puerto 7). La conexión insume 10 segmentos: los mismos 3 de apertura y 3 de cierre que en `discard`, pero 4 de transferencia, porque n34 devuelve los 10 bytes recibidos en un segmento propio (`[P.]`, `length 10`)  — Servicios `discard` y `echo` sobre TCP 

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

## 27.e — Estados: SYN_SENT, FIN_WAIT_2 y TIME_WAIT

**SYN_SENT**: Es un estado de apertura, propio del extremo que abre activamente la conexión. Al intentar establecerla, ese extremo envía un segmento con el flag **SYN** y permanece en **SYN_SENT** hasta recibir el **SYN, ACK** del otro extremo.

Para provocar y observar estos estados se utiliza `netcat` (`nc`), una herramienta de línea de comandos que permite abrir conexiones TCP o UDP directamente desde la terminal. Su función es conectar un socket de red con la entrada y la salida estándar: lo que se escribe en el extremo cliente (n34) se transmite por la red, y lo que llega por la red se imprime en la consola del extremo servidor (n33).

En la terminal de n33, que actúa como servidor, se ejecuta: 
```bash
iptables -A INPUT -p tcp --dport 8000 -j DROP 
```
De este modo se descartan los paquetes entrantes al puerto 8000, por lo que el `SYN` del cliente queda sin respuesta.

En n34 se inicia una conexión con `nc` en segundo plano:
```bash 
nc 16.0.5.130 8000 &
```
La consola devuelve el número de proceso y la conexión permanece en estado **SYN_SENT**. Para comprobarlo se ejecuta: 
```bash 
ss -tan | grep 8000
```
Finalizada la prueba se retira la regla y se restituye el estado original: 
```bash
# En n33:
iptables -D INPUT -p tcp --dport 8000 -j DROP

# En n34:
killall nc
```
**FIN_WAIT_2**: Es un estado del extremo que ejecuta el cierre activo, es decir el que manda el primer **FIN** (en esta prueba, n34). Una vez que ese **FIN** fue confirmado con un **ACK**, el socket queda en **FIN_WAIT_2** esperando el **FIN** del otro extremo, que todavía puede seguir transmitiendo: el cierre es independiente en cada sentido.
Para poder observar el estado es necesario que n33 demore el envío de su propio **FIN**. Con ese fin se ejecuta: 

En n33: 
```bash 
python3 -c 'import socket, time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("",8000)); s.listen(1); c,_=s.accept(); print(c.recv(1024)); time.sleep(60)'
```

En n34 se lanza la transferencia de prueba: 
```bash
echo "Hola" | nc -N 16.0.5.130 8000 &
```
y, antes de que n33 despierte, se consulta de inmediato el estado en n34: 
```bash 
ss -tan | grep 8000
```
La consola muestra el estado **FIN_WAIT_2**. El mismo socket visto desde n33 figura en estado `CLOSE_WAIT`: ese es el lado que recibió el **FIN** y todavía no cerró el suyo.

**TIME_WAIT**:  Es un estado del extremo que ejecuta el cierre activo. Ese extremo ya mando su **FIN** y el **ACK** final, pero mantiene el socket retenido un tiempo 2MSL (*Maximum Segment Lifetime*), que en Linux está fijado en 60 segundos por el kernel. 

Si el último **ACK** que mando n34 se pierde en la red, n33 va a retransmitir su **FIN**; como n34 todavía está en **TIME_WAIT**, puede volver a responderle **ACK**.

Para esta prueba se reutilizan los programas del inciso 27.a. En n34 se genera el archivo de prueba: 
```bash
head -c 200000 /dev/urandom > /tmp/file-in
```
Luego, en n33 se pone en escucha el receptor: 
```bash
python3 /media/sf_tpi/tp3/src/tcp_recv.py 8000 /tmp/file-out
```
A continuación se envía el archivo desde n34: 
```bash
python3 /media/sf_tpi/tp3/src/tcp_send.py 16.0.5.130 8000 /tmp/file-in
```
Antes de que el socket se libere, se consulta el estado en n34: 
```bash
ss -tan | grep 8000
```
Se observa entonces el estado **TIME_WAIT**.

El valor de 2MSL de la plataforma no se puede leer de un parametro configurable: en Linux está compilado en el kernel como `TCP_TIMEWAIT_LEN` y no se expone por `sysctl` (el parámetro `net.ipv4.tcp_fin_timeout`, que suele confundirse con este, controla en realidad el tiempo máximo en `FIN_WAIT_2`). La única forma de determinarlo sobre la plataforma es cronometrarlo, midiendo cuánto tarda el socket en desaparecer de la tabla desde que entra en `TIME_WAIT`: 
```bash
t0=$(date +%s)
while ss -tan | grep -q TIME-WAIT; do sleep 1; done
echo "TIME_WAIT duro $(( $(date +%s) - t0 )) segundos"
```

### Conclusiones — Cierre de conexión TCP

* **Estado del cierre activo:** El extremo que inicia el cierre activo queda en estado **`TIME_WAIT`** durante `2MSL` (en Linux este valor está fijado en **60 segundos** por el kernel) antes de liberar definitivamente el socket.
* **Cantidad de segmentos:** Conceptualmente el cierre son **cuatro acciones** (`FIN` → `ACK` → `FIN` → `ACK`), porque TCP es full dúplex y cada sentido se cierra de forma independiente. En la práctica suelen viajar en **3 segmentos**, que es lo observado en la captura del inciso 27.a: el extremo que recibe el primer `FIN` no tiene más datos que enviar y agrupa su `ACK` con su propio `FIN` en un mismo segmento (*piggybacking*).
* **Otras variantes de cierre:**
  * **Medio cierre (*half-close*):** El extremo que cierra lo hace sólo en su sentido de escritura (`shutdown(SHUT_WR)`) y sigue en condiciones de recibir, que es el mecanismo utilizado por `tcp_send.py` en el inciso 27.a.
  * **Cierre simultáneo:** Ambos extremos envían `FIN` al mismo tiempo, pasando por el estado `CLOSING` antes de `TIME_WAIT`.
  * **Cierre abrupto (abortivo):** Uno de los extremos envía un segmento con el flag **`RST`**, destruyendo la conexión inmediatamente sin pasar por `TIME_WAIT`.

![](capturas/Ejercicio27e_foto1_syn_sent.png)
*Figura 16. Estado `SYN_SENT`. Con el puerto 8000 de n33 bloqueado por `iptables`, el `SYN` emitido por n34 no obtiene respuesta y el socket `16.0.0.10:59016 -> 16.0.5.130:8000` permanece en `SYN-SENT`. La columna `Send-Q` en 1 indica el segmento pendiente de confirmación.*

![](capturas/Ejercicio27e_foto2_fin_wait2.png)
*Figura 17. Estado `FIN_WAIT_2`. n33 recibió los datos y quedó dormido sin cerrar; n34, que ya envió su `FIN` mediante `nc -N`, muestra el socket `16.0.0.10:38900` en `FIN-WAIT-2` a la espera del `FIN` del otro extremo.*

![](capturas/Ejercicio27e_foto3_time_wait.png)
*Figura 18. Estado `TIME_WAIT`. Tras completarse la transferencia de los 200 000 bytes, n34 --extremo que inició el cierre-- retiene los sockets en `TIME-WAIT`. Se observan dos: el de la transferencia y el de la prueba anterior, que ya recibió el `FIN` de n33 y transitó de `FIN-WAIT-2` a `TIME-WAIT`.*

![](capturas/Ejercicio27e_foto4_2msl.png)
*Figura 19. Medición del 2MSL. El bucle cronometra la permanencia del socket `16.0.0.10:52942` en `TIME-WAIT`, desde que se cierra la conexión hasta que desaparece de la tabla, y arroja **61 segundos**. El valor corresponde a los 60 segundos que el kernel de Linux fija en `TCP_TIMEWAIT_LEN` más el segundo de granularidad del propio bucle de medición (`sleep 1`).*

## 27.f — Conexión a un puerto sin proceso escuchando

Para esta prueba se emplea `tcpdump`, un analizador de paquetes por línea de comandos. Cumple la misma función que Wireshark, pero se ejecuta directamente en la terminal y sin interfaz gráfica: captura y muestra en tiempo real los encabezados de los paquetes que entran y salen por una interfaz de red.

En n33 se captura sobre un puerto sobre el que no hay ningún proceso en escucha:
```bash
tcpdump -i eth0 -n tcp port 9999
```
`-i eth0`: indica la interfaz de red sobre la que va a escuchar.

`-n`: desactiva la resolución de nombres. Hace que muestre las direcciones IP y los puertos en números, por ejemplo 16.0.5.130:9999

`tcp port 9999`: es el filtro de captura.

Desde n34 se intenta abrir una conexión contra ese puerto: 
```bash 
nc -v 16.0.5.130 9999
```
`nc` termina en el acto devolviendo `nc: connect to 16.0.5.130 port 9999 (tcp) failed: Connection refused`.

Al interrumpir la captura en n33 con `Ctrl + C`, la salida de `tcpdump` contiene exactamente dos paquetes por intento:

`16.0.0.10.<puerto_efímero> > 16.0.5.130.9999: Flags [S]` → el SYN enviado por n34.

`16.0.5.130.9999 > 16.0.0.10.<puerto_efímero>: Flags [R.]` → la respuesta RST, ACK de n33.

### Conclusiones — Conexión a un puerto cerrado

* **Notificación de TCP:** Al recibir un segmento `SYN` en un puerto donde no hay ningún proceso en estado `LISTEN`, el stack TCP del host destino responde de forma inmediata y activa con un segmento que lleva los flags **`RST, ACK`** (mostrado como `[R.]` en `tcpdump`).
* **Significado de los flags:** El `ACK` acusa recibo del `SYN` recibido (`ack = seq + 1`) y el `RST` (*Reset*) ordena abortar el intento de conexión al instante, sin iniciar el *3-way handshake* ni dejar el socket en espera.
* **Efecto en el cliente:** Al recibir el `RST, ACK`, el sistema operativo del cliente cierra el socket inmediatamente y le devuelve a la aplicación el error **`Connection refused`**.

![](capturas/Ejercicio27f_foto1_rst.png)
*Figura 20. Conexión a un puerto sin proceso en escucha. `nc` en n34 falla de inmediato con `Connection refused`. El intento se repitió dos veces y `tcpdump` en n33 registra exactamente dos paquetes por intento (`4 packets captured`): el `SYN` de n34 --con las opciones habituales `mss 1460, sackOK, TS, wscale 7`-- y la respuesta `RST, ACK` (`[R.]`), que llega en el mismo microsegundo, lleva `ack = seq + 1` y `win 0`, y aborta la conexión sin llegar a establecerla.*

## 27.g — Activación del control de flujo

Para forzar la activación del control de flujo se ejecutó el receptor en modo `--lento`, que reduce el buffer de recepción mediante `setsockopt(SO_RCVBUF, 2048)` e introduce una demora entre lecturas sucesivas. El emisor, en cambio, transmite a la velocidad del enlace.

**Secuencia observada en la captura**

1. Los ACK enviados por n33 anuncian una ventana que decrece a medida que su buffer se llena.
2. Aparecen segmentos marcados `[TCP ZeroWindow]`: n33 anuncia `Win=0`, indicando que no dispone de espacio libre.
3. n34 detiene la transmisión y envía `[TCP ZeroWindowProbe]`, segmentos de un byte que consultan periódicamente si se liberó espacio. Su función es evitar un bloqueo mutuo: si el emisor esperara de forma pasiva y el ACK que reabre la ventana se perdiera, la conexión quedaría detenida de manera permanente.
4. Cuando la aplicación consume datos, n33 envía `[TCP Window Update]` con `Win>0` y la transferencia se reanuda.
5. El ciclo se repite durante toda la transferencia.

**Mediciones**

| | Valor observado |
|---|---|
| Ventana máxima anunciada por n33 | ≈ 1460 bytes |
| Duración de la transferencia | 27 s |
| Caudal efectivo | ≈ 7,4 KB/s |
| Segmentos `ZeroWindow` o `Window Update` | 275 de 1390 (19,8 %) |

La ventana anunciada no alcanza los 2048 bytes solicitados en `SO_RCVBUF` porque el núcleo de Linux reserva una fracción del buffer para estructuras internas y anuncia únicamente el espacio restante. El caudal resultante queda determinado por la velocidad a la que la aplicación receptora consume los datos y no por la capacidad del enlace.

**Observación sobre la medición:** el control de flujo limita al TCP del emisor y no de manera inmediata a la aplicación. Mientras exista espacio en el buffer de envío del socket, `sendall()` retorna sin bloquearse y los bytes quedan encolados en el núcleo, de modo que el programa emisor puede finalizar antes de que la transferencia haya concluido en la red. Por ese motivo la duración se midió sobre la captura y no sobre el tiempo de ejecución del emisor.

![](capturas/Ejercicio27g_foto1_zerowindow.png)
*Figura 21. Segmentos `[TCP ZeroWindow]` y `[TCP Window Update]` emitidos por n33 con el receptor en modo lento. El panel de detalle confirma `Window size value: 0`. De 1390 paquetes capturados, 275 (19,8 %) corresponden a estos dos eventos.*

![](capturas/Ejercicio27g_foto2_ventana.png)
*Figura 22. Gráfico Window Scaling del sentido n34 → n33: la ventana anunciada por el receptor oscila continuamente entre 0 y ~1460 bytes durante los 27 s que dura la transferencia, cerrándose cada vez que el buffer se llena y reabriéndose cuando la aplicación consume.*

## 27.h — Pérdida en un enlace

Se agregó pérdida artificial a la interfaz de salida de n34 con
`tc qdisc add dev eth0 root netem loss 20%` (equivalente a configurar *loss* en
las propiedades del enlace en CORE) y se repitió la transferencia con el
receptor en modo normal.

Se ensayaron dos niveles de pérdida, con resultados cualitativamente distintos:

| Pérdida | Duración de la transferencia | Paquetes anómalos | Mecanismo de recuperación |
|---|---|---|---|
| **0 %** | **4 ms** | — | — |
| **5 %** | 4 ms (sin penalidad apreciable) | 3,6 % | solo **Fast Retransmit** |
| **20 %** | **≈ 1 s** (≈ 250× más lento) | **30,3 %** | Fast Retransmit **y timeouts (RTO)** |

Con 5 % de pérdida y un RTT de 0,17 ms, TCP recuperó todas las pérdidas mediante
**Fast Retransmit** (3 ACK duplicados, ~1 RTT de penalidad) sin llegar a vencer
ningún RTO, cuyo valor mínimo en Linux es de 200 ms. El costo se pagó en
**segmentos retransmitidos** y no en tiempo: se transmitieron 151 segmentos en
lugar de los 139 teóricos. Recién al elevar la pérdida al 20 % se producen
timeouts, y allí la penalidad temporal pasa a ser dominante.

**Mecanismo activado:** el control de congestión, no el de flujo.

El receptor consume los datos a plena velocidad, de modo que la ventana que anuncia (`rwnd`) no se reduce en ningún momento. Lo que se modifica es la tasa de pérdida de segmentos, que el emisor detecta de dos maneras:

| Evento | Cómo lo detecta | Reacción |
|---|---|---|
| **3 ACK duplicados** | el receptor repite el mismo ACK | **Fast Retransmit** + Fast Recovery: `ssthresh = cwnd/2`, `cwnd = ssthresh` |
| **Timeout (RTO)** | no llega ningún ACK | `ssthresh = cwnd/2`, **`cwnd = 1`** y vuelve a Slow Start |

En la captura se observan segmentos marcados `[TCP Retransmission]`, `[TCP Fast Retransmission]`, `[TCP Dup ACK]` y `[TCP Out-Of-Order]`. El gráfico *Time Sequence (Stevens)* muestra los tramos horizontales en los que la transmisión se detiene a la espera del vencimiento del temporizador, seguidos de ráfagas de retransmisión.

En los tres escenarios ensayados el archivo se recibió completo y con hash SHA-256 coincidente: TCP recupera la totalidad de los datos perdidos retransmitiendo desde el primer byte no reconocido. El costo de la pérdida se paga en segmentos adicionales y, cuando llegan a vencer temporizadores de retransmisión, también en tiempo.

![](capturas/Ejercicio27h_foto1_retransmisiones.png)
*Figura 23. Anomalías detectadas por Wireshark con 20 % de pérdida: `[TCP Fast Retransmission]`, `[TCP Retransmission]` (incluso del segmento FIN), `[TCP Dup ACK]` y `[TCP Out-Of-Order]`. 82 de 271 paquetes (30,3 %) corresponden a eventos de recuperación.*

![](capturas/Ejercicio27h_foto2_stevens.png)
*Figura 24. Gráfico Time Sequence (Stevens) del sentido n34 → n33. Se observan cuatro mesetas planas de ~200 ms —cada una corresponde a un RTO vencido, cuyo mínimo en Linux es precisamente 200 ms— seguidas de ráfagas verticales de retransmisión.*

![](capturas/Ejercicio27h_foto3_integridad.png)
*Figura 25. Verificación de integridad: con `netem loss 20%` activo, el archivo recibido conserva el mismo hash SHA-256 que el original.*

### Resumen: los dos controles

| | Control de **flujo** (27.g) | Control de **congestión** (27.h) |
|---|---|---|
| Protege a | el **receptor** (su buffer) | la **red** (routers y enlaces) |
| Variable | `rwnd` | `cwnd` |
| Quién la fija | el receptor, **explícitamente** en el campo Window | el emisor, **por inferencia** |
| Se dispara con | una aplicación que no lee | pérdidas: timeout o 3 ACK duplicados |
| Alcance | extremo a extremo, 2 equipos | toda la red, muchos flujos |

El emisor transmite como máximo **`min(cwnd, rwnd)`** bytes sin confirmar: en
27.g el que limita es `rwnd`, en 27.h es `cwnd`.

---

# Conclusiones

El trabajo permitió contrastar los dos protocolos de transporte sobre una misma
topología, con los mismos programas y el mismo archivo, variando únicamente el
protocolo utilizado.

**El fin de la transferencia.** UDP no provee ninguna forma de señalar que una
transmisión terminó, de modo que el criterio debió definirse a nivel de aplicación:
un datagrama de longitud cero. TCP, en cambio, lo resuelve dentro del protocolo, ya
que el segmento FIN hace que `recv()` devuelva una secuencia vacía. La diferencia se
hizo evidente al interoperar con netcat: sobre TCP la transferencia finaliza sola en
ambos sentidos, mientras que sobre UDP el receptor no se entera de que la
transmisión concluyó, porque netcat no adopta la convención definida por nosotros.

**La confiabilidad.** Es el contraste más claro del trabajo. Con 30 % de pérdida
configurada, UDP entregó 76 800 de los 102 400 bytes enviados y un hash distinto al
original, sin que ninguno de los dos extremos lo advirtiera. Con 20 % de pérdida,
TCP entregó el archivo completo y con el hash coincidente. El costo de esa garantía
es temporal: la transferencia pasó de 4 ms a aproximadamente 1 s.

**Los dos controles.** Las pruebas permitieron activarlos por separado y verificar
que responden a causas distintas. El control de flujo se activó al frenar
deliberadamente al receptor: la ventana anunciada descendió hasta `Win=0` y el
emisor quedó limitado a unos 7,4 KB/s, determinados por la velocidad de consumo de
la aplicación y no por la capacidad del enlace. El control de congestión se activó
al introducir pérdida, con el receptor leyendo a plena velocidad y sin reducir en
ningún momento su ventana. El emisor transmite como máximo `min(cwnd, rwnd)`: en el
primer caso el límite lo impuso `rwnd`, en el segundo `cwnd`.

**El costo de la pérdida no siempre es tiempo.** Con 5 % de pérdida la transferencia
no mostró penalidad temporal apreciable: Fast Retransmit recuperó cada segmento en
aproximadamente un RTT, y el costo se pagó en segmentos adicionales (151 frente a
los 139 teóricos). La penalidad temporal apareció recién al 20 %, cuando comenzaron
a vencer temporizadores de retransmisión, cuyo mínimo en Linux es de 200 ms.

**El estado como consecuencia del diseño.** La diferencia entre ambos protocolos se
refleja también en lo que el sistema operativo mantiene por cada socket. UDP sólo
muestra `UNCONN`, mientras que TCP expone una máquina de estados completa, de la que
se generaron y capturaron `SYN_SENT`, `FIN_WAIT_2`, `CLOSE_WAIT` y `TIME_WAIT`. Este
último resultó el más ilustrativo: el extremo que cierra activamente retiene el
socket durante 2MSL —61 segundos medidos sobre la plataforma, correspondientes a los
60 que el kernel de Linux fija en `TCP_TIMEWAIT_LEN`— para poder responder una
eventual retransmisión del FIN del otro extremo. Nada de esto existe en UDP,
simplemente porque no hay conexión que administrar.
