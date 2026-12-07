# Demo TP3 — Capa de Transporte

> **El único archivo que hay que tener abierto durante la llamada.**
> Para cada paso: **quién**, **qué ejecuta**, **qué se ve**, **qué dice** y
> **qué puede preguntar el profe**.

---

## Cómo está armado

Los comandos van **a mano**, salvo cuatro incisos donde tipear en vivo es
injugable (un one-liner de Python de 200 caracteres, un heredoc, un cronómetro).
Esos cuatro van por script, y el script **imprime cada comando en amarillo antes
de ejecutarlo**, así se ve igual qué está corriendo.

**Regla única: primero n33, después n34.** (La excepción es el paso 10.)

### Las rutas, por si te olvidás

Todo está en la **carpeta compartida de la máquina virtual**. Los comandos de
este archivo ya vienen con la ruta completa escrita: no hay que definir nada.

| | |
|---|---|
| **Los programas** | `/media/sf_tpi/tp3/src/` |
| **El script** | `/media/sf_tpi/tp3/demo/demo.sh` |
| **La topología y `levantar.sh`** | `/media/sf_tpi/tp2/` |
| **n33** (receptor) | `16.0.5.130` |
| **n34** (emisor) | `16.0.0.10` |

Si te perdés, desde cualquier nodo:

```bash
ls /media/sf_tpi/tp3/src/
```

Tienen que aparecer `udp_send.py`, `udp_recv.py`, `tcp_send.py` y `tcp_recv.py`.
Si la carpeta no existe, la compartida no está montada: reiniciar la VM.

### Entre inciso e inciso

```bash
bash /media/sf_tpi/tp3/demo/demo.sh limpiar
```

> **Esto no es opcional.** Mata procesos colgados, saca el `netem` y borra la
> regla de `iptables`. El profe va a saltar de un punto a otro sin orden, y el
> error más probable de toda la demo es arrastrar basura del inciso anterior.

| Comando | Para qué |
|---|---|
| `bash /media/sf_tpi/tp3/demo/demo.sh chequeo` | Verifica que esté todo listo. **En los dos nodos, antes de empezar.** |
| `bash /media/sf_tpi/tp3/demo/demo.sh limpiar` | Deja el nodo en cero. Ante cualquier duda, esto. |

---

## Reparto

| Quién | Pasos | Incisos |
|---|---|---|
| **Lautaro** | 1 – 6 | todo el punto 26 (UDP) |
| **Matías** | 7, 8, 15, 16 | 27.a, 27.b, 27.g, 27.h |
| **David** | 9 – 14 | 27.c, 27.d, 27.e, 27.f |

El que no está mostrando conviene que tenga este archivo abierto para soplar.

---

## Antes de la llamada (30 min antes)

1. CORE → abrir `tp2/topologia.imn` → **Start**
2. En la VM: `sudo bash /media/sf_tpi/tp2/configs/levantar.sh` → debe decir **25/25**
3. Terminal de **n33** y de **n34**, lado a lado, **letra grande** (Ctrl + Shift + `+`)
4. En cada una: `bash /media/sf_tpi/tp3/demo/demo.sh chequeo` → tiene que dar **todo OK**
5. Ensayar el paso 7 entero
6. Compartir pantalla con **CORE + las dos terminales** visibles

### Al abrir

> *"Trabajamos sobre la misma topología del TP2: n34 es el emisor, n33 el
> receptor. Los programas están en una carpeta compartida de la VM."*

---

# PUNTO 26 — UDP  · Lautaro

## Paso 1 · 26.a — Transferencia por UDP

> **Enunciado — 26.a**
> Programar en el lenguaje de su elección mediante la API socket un programa UDP que pueda enviar un archivo y luego otro programa que pueda recibirlo. Correrlo desde el host n34 y enviar información hacia el n33.


```bash
# n33
python3 /media/sf_tpi/tp3/src/udp_recv.py 8000 /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
head -c 102400 /dev/urandom > /tmp/file-in
sha256sum /tmp/file-in
python3 /media/sf_tpi/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Se ve:** `enviados 102400` · `recibidos 102400` · los dos hashes iguales.
El receptor **termina solo**.

**Decir:**
- `udp_send.py` manda con `sendto()`, `udp_recv.py` recibe con `recvfrom()`.
- **UDP no tiene fin de flujo**, así que el fin lo inventamos nosotros: un
  **datagrama vacío** que el receptor toma como EOF.
- Es una decisión de diseño. Un string mágico, un encabezado con la longitud
  total o un timeout servirían igual. El punto es que **UDP no te la da hecha**.

**Si pregunta…**
- *"¿Por qué no un timeout?"* → Habría que elegir el valor: corto corta
  transferencias lentas, largo hace esperar de gusto. El datagrama vacío es
  determinístico, pero **si se pierde el receptor cuelga** (paso 5).
- *"¿Y si el archivo es más grande que un datagrama?"* → Se parte en bloques de
  1024. UDP no reensambla ni reordena: se escribe en orden de llegada.

## Paso 2 · 26.b — Interoperar con netcat

> **Enunciado — 26.b**
> Hacer interactuar los dos programas desarrollados con la herramienta (netcat), por ejemplo el cliente contra: `nc -u -l 8000 > /tmp/file-out` o el servidor recibiendo desde: `cat /tmp/file-in | nc -u SERVERIP 8000`.


**Sentido 1 — nuestro emisor contra netcat**
```bash
# n33
nc -u -l 8000 > /tmp/file-out        # cortar con Ctrl+C al terminar
sha256sum /tmp/file-out
```
```bash
# n34
python3 /media/sf_tpi/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Sentido 2 — netcat contra nuestro receptor**
```bash
# n33
python3 /media/sf_tpi/tp3/src/udp_recv.py 8000 /tmp/file-out     # NO termina solo: Ctrl+C
sha256sum /tmp/file-out
```
```bash
# n34
cat /tmp/file-in | nc -u -w2 16.0.5.130 8000
```

**Decir:**
- Son intercambiables porque **ninguno define un protocolo de aplicación**:
  los dos escriben y leen bytes dentro de datagramas.
- **Lo que no es intercambiable es la marca de fin.** netcat no manda nuestro
  datagrama vacío, así que hay que cortar el receptor a mano. Esa es la
  limitación de UDP, en vivo.

**Si pregunta…**
- *"¿Entonces su programa está mal?"* → No: el criterio es nuestro y está
  documentado. Lo que muestra la prueba es que **UDP no impone ninguno**, así
  que dos implementaciones distintas se entienden en los datos pero no en el fin.

## Paso 3 · 26.c — Puerto sin servidor   📡 `udp || icmp`

> **Enunciado — 26.c · primera parte**
> Intentar enviar datos antes de que el server esté corriendo y ver cómo notifica esto el stack TCP/IP.


> Arrancar Wireshark en **n34** antes de mandar.

```bash
# n33 — verificar que no haya nada escuchando
ss -u -a -n | grep 8000
```
```bash
# n34
head -c 38 /dev/urandom > /tmp/file-in
python3 /media/sf_tpi/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Se ve:** 4 paquetes → UDP `Len=38`, ICMP, UDP `Len=0`, ICMP.
En el detalle: **`Type: 3`** / **`Code: 3`**.

**Decir:**
- **`sendto()` no falló.** El emisor imprimió "enviados": para él salió todo
  bien. El aviso vuelve después, por ICMP, de forma asincrónica.
- **Un ICMP por cada datagrama**, porque UDP no tiene estado: cada uno se
  descarta por separado.
- El ICMP devuelve adentro la cabecera IP y la UDP del original: así el emisor
  sabría **cuál** se rechazó.

**Si pregunta…**
- *"¿Cómo se entera la aplicación?"* → Sólo si el socket hizo `connect()`: ahí
  el próximo `sendto()` falla con `ConnectionRefusedError`. Sin `connect()` el
  ICMP queda en el kernel y **la aplicación nunca se entera**.
- *"¿Y en TCP?"* → Es un `RST` del propio TCP, no un ICMP (paso 14).

## Paso 4 · 26.c — Estados en `ss`   ⚙ script

> **Enunciado — 26.c · segunda parte**
> Ver con `ss` o `netstat` los estados comparar al usar netcat.


```bash
bash /media/sf_tpi/tp3/demo/demo.sh 26c2      # sólo n33
```

> Van 9 comandos con procesos en segundo plano y `pkill` entre medio: por eso va
> por script. Imprime cada uno antes de correrlo.

**Se ve:** nuestro receptor → `UNCONN`. netcat → `UNCONN`. TCP → `LISTEN`.

**Decir:**
- **UDP no tiene estados de conexión.** Hay un socket ligado a un puerto y nada más.
- Da igual nuestro programa o netcat: el kernel no los distingue, porque **no hay
  nada que establecer**.
- TCP tiene una máquina de estados entera: `LISTEN`, `ESTAB`, `FIN-WAIT`,
  `TIME-WAIT` (pasos 11 a 13).

## Paso 5 · 26.c — Pérdida en el enlace   📡 `udp.port == 8000`

> **Enunciado — 26.c · tercera parte**
> Ver qué sucede si se agrega pérdida a alguno de los enlaces por los cuales pasa el tráfico.


```bash
# n33
python3 /media/sf_tpi/tp3/src/udp_recv.py 8000 /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
tc qdisc add dev eth0 root netem loss 30%
head -c 102400 /dev/urandom > /tmp/file-in
sha256sum /tmp/file-in
python3 /media/sf_tpi/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
tc qdisc del dev eth0 root
```

**Se ve:** `enviados 102400` · `recibidos ~76800` · **hashes distintos**.

**En Wireshark — esto es lo que lo hace visible.** Capturando en **n33** (el lado
que recibe), la barra de estado de abajo a la derecha muestra el total de paquetes:
en vez de los **101** esperados (100 datagramas de datos + el de fin) van a
aparecer unos **75**. Se cuenta a simple vista y no hace falta ningún gráfico.

> Capturar en **n33** y no en n34: la pérdida la introduce `netem` a la **salida**
> de n34, así que desde n34 se verían los 101 saliendo igual. Los que faltan sólo
> se notan del lado del que recibe.

**Decir:**
- 30 % de pérdida, y el archivo llega **mutilado y sin aviso**.
- El emisor sigue diciendo que mandó todo. **No hay retransmisión ni detección.**
- **Dato fino:** acá el datagrama de EOF sobrevivió. Si se hubiera perdido, el
  receptor quedaba colgado para siempre. Una marca de fin **sin ACK ni timeout no
  es confiable**.
- *(Guardar la comparación para el paso 16.)*

**Si pregunta…**
- *"¿Cómo lo arreglarían?"* → Numerando los datagramas, con ACK y retransmisión
  por timeout. Es decir, **reimplementando TCP arriba de UDP** — que es
  literalmente lo que hace QUIC.
- *"¿Por qué 75 y no 70?"* → `netem` descarta con probabilidad 30 % paquete a
  paquete; 75 de 100 es una muestra, no una garantía.

## Paso 6 · 26.d — Formato del datagrama   📡 `udp.port == 8000`

> **Enunciado — 26.d**
> Para las pruebas anteriores capturar tráfico y ver el formato de los datagramas UDP y como se encapsulan en IP.


```bash
# n33
python3 /media/sf_tpi/tp3/src/udp_recv.py 8000 /tmp/file-out
```
```bash
# n34 — 24 bytes, para que la cuenta quede a la vista
head -c 24 /dev/urandom > /tmp/file-in
python3 /media/sf_tpi/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Decir — la cadena, de abajo hacia arriba:**

```
24 (datos)  +  8 (cabecera UDP)  =  32    ← campo Length de UDP
32          + 20 (cabecera IP)   =  52    ← Total Length de IP
52          + 14 (Ethernet)      =  66    ← frame on wire
```

- El encabezado UDP son **8 bytes**: puerto origen, destino, longitud y checksum,
  16 bits cada uno.
- **El `Length` cuenta cabecera + datos**, no sólo los datos. Es el error clásico.
- `IP Protocol = 17` identifica a UDP dentro de IP.
- El último datagrama, `Len=0`, mide **42 bytes** de frame: 14 + 20 + 8.

**Si pregunta…**
- *"¿El checksum es obligatorio?"* → En IPv4 es opcional; en **IPv6 es
  obligatorio**, porque IPv6 no tiene checksum de cabecera.
- *"¿Por qué 14 de Ethernet?"* → 6 destino + 6 origen + 2 de tipo.

---

# PUNTO 27 — TCP

## Paso 7 · 27.a — Sesión completa · Matías   📡 `tcp.port == 8000`

> **Enunciado — 27.a**
> Programar en el lenguaje de su elección mediante la API socket un programa TCP que pueda enviar un archivo y luego otro programa que pueda recibirlo. Correrlo desde el host n34 y enviar información hacia el n33.


```bash
# n33
python3 /media/sf_tpi/tp3/src/tcp_recv.py 8000 /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
head -c 200000 /dev/urandom > /tmp/file-in
sha256sum /tmp/file-in
python3 /media/sf_tpi/tp3/src/tcp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Decir:**
- Apertura: `SYN` / `SYN,ACK` / `ACK`, con **`MSS=1460`** y **`SACK_PERM`**.
- **El cierre son 3 segmentos, no 4.** Conceptualmente son cuatro acciones —TCP
  es full dúplex y cada sentido cierra por su cuenta— pero n33 no tiene datos
  que mandar y **junta su ACK con su FIN** (*piggybacking*).
- **El FIN consume número de secuencia:** 200 000 bytes numerados 1 a 200 000, el
  FIN ocupa el **200 001**, y n33 lo reconoce con **`Ack=200002`**.
- n33 nunca mandó datos: mantuvo `Seq=1` toda la sesión.
- Acá **no hizo falta inventar el fin**: `shutdown(SHUT_WR)` manda el FIN y del
  otro lado `recv()` devuelve vacío.

**Si pregunta…**
- *"¿Por qué `sendall()` y no `send()`?"* → `send()` puede escribir menos bytes
  de los pedidos; `sendall()` reintenta hasta completar el bloque.
- *"¿Por qué `shutdown` y no `close()`?"* → `shutdown(SHUT_WR)` cierra sólo el
  sentido de escritura: manda el FIN pero **el socket sigue pudiendo recibir**.
  Es el medio cierre.
- *"¿Y si el cierre fuera en 4?"* → Pasa cuando el que recibe el FIN todavía
  tiene datos: manda el ACK primero y su FIN después.

## Paso 8 · 27.b — Interoperar con netcat · Matías

> **Enunciado — 27.b**
> Hacer interactuar los dos programas desarrollados con la herramienta (netcat), por ejemplo el cliente contra: `nc -N -l 8000 > /tmp/file-out` o el servidor recibiendo desde: `cat /tmp/file-in | nc -N SERVERIP 8000`.


**Sentido 1**
```bash
# n33
nc -N -l 8000 > /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
python3 /media/sf_tpi/tp3/src/tcp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Sentido 2**
```bash
# n33
python3 /media/sf_tpi/tp3/src/tcp_recv.py 8000 /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
cat /tmp/file-in | nc -N 16.0.5.130 8000
```

**Decir:**
- **La diferencia con el paso 2:** acá el receptor **sí termina solo**. El `-N`
  de netcat y nuestro `shutdown(SHUT_WR)` producen **el mismo FIN**, y el FIN
  hace que `recv()` devuelva vacío.
- Sin ese FIN el receptor quedaría bloqueado — por eso `nc` **sin** `-N` cuelga.

## Paso 9 · 27.c — `inetd` como super servidor · David   ⚙ script

> **Enunciado — 27.c**
> En el nodo n34 levantar con el super daemon `inetd` algunos servicios extras, como tcp echo, discard y otros. Chequear los servicios TCP y UDP activos.


```bash
bash /media/sf_tpi/tp3/demo/demo.sh 27c       # sólo n34
```

> Es un heredoc de 6 líneas para el `inetd.conf`: por eso va por script.

**Se ve:** seis sockets (7, 9 y 13, en TCP y UDP) con **el mismo `pid`**.

**Decir:**
- Un solo proceso escucha en todos los puertos, en lugar de un demonio por
  servicio. Por eso se llama **super servidor**.
- `echo`, `discard` y `daytime` son **servicios internos**: los atiende el propio
  `inetd` sin lanzar nada externo. Para otros lanzaría el binario bajo demanda.
- `nowait` en TCP = un proceso por conexión; `wait` en UDP = uno solo para todo.
- La config va **en el directorio del nodo**: `/tmp` está compartido con la VM y
  no se puede escribir desde el namespace.

**Si pregunta…**
- *"¿De dónde salen los puertos?"* → De `/etc/services`. El `inetd.conf` nombra
  los servicios y los resuelve ahí.
- *"¿Lo instalaron?"* → No, ya venía (`inetutils-inetd`).

## Paso 10 · 27.d — `discard` y `echo` · David   ⚠ **roles invertidos** · 📡 `tcp.port == 7 || tcp.port == 9`

> **Enunciado — 27.d**
> Desde el nodo n33 realizar una conexión TCP y enviar datos mediante un programa cliente de su elección al servicio discard, y al echo. Capturar el tráfico con la herramienta tcpdump o wireshark y analizar la cantidad de segmentos, los flags utilizados y las opciones extras que llevan los encabezados tcp.


> **Acá el servidor es n34** (tiene el `inetd`) **y el cliente es n33.**
> Requiere el paso 9.

**El enunciado pide contar segmentos, ver flags y ver opciones.** Las tres cosas
se leen mucho mejor en Wireshark que en `tcpdump`, y con **una sola captura**
alcanza para los dos servicios.

Arrancar Wireshark en **n34** con el filtro de arriba, y después:

```bash
# n34 — confirmar que inetd sigue levantado
ss -atunp | grep -E ':7 |:9 '
```
```bash
# n33 — los dos servicios, uno detrás del otro
echo "Hola discard" | nc -N 16.0.0.10 9
echo "Hola echo"    | nc -N 16.0.0.10 7
```

**Cómo mostrarlo en Wireshark:**

1. **Cantidad de segmentos** → *Statistics → Conversations → pestaña TCP*.
   Salen las dos conversaciones con su columna `Packets`: **8** para discard
   (puerto 9) y **10** para echo (puerto 7). El número que pide el enunciado,
   contado por la herramienta.
2. **Flags** → seleccionar un segmento y desplegar *Transmission Control
   Protocol → Flags*. Se ven los bits con nombre, no las abreviaturas de
   `tcpdump`.
3. **Opciones** → desplegar *Options* en el `SYN`: `MSS`, `SACK permitted`,
   `Timestamps`, `Window scale`, cada una como un ítem aparte.

**Decir:**
- **`discard` (9): 8 segmentos** — 3 de apertura, el de datos con su ACK, 3 de
  cierre. **Sin respuesta de aplicación**: tira lo que recibe.
- **`echo` (7): 10 segmentos** — los mismos 6, pero **4 de transferencia**,
  porque devuelve los datos en un segmento propio que hay que confirmar.
- **Flags:** `SYN`, `SYN,ACK`, `ACK` puro (`len 0`), `PSH,ACK` (lleva datos), `FIN,ACK`.
- **Opciones del `SYN`:** `MSS 1460`, `SACK permitted`, `Timestamps`, `Window
  scale 7`, más `NOP` de alineación. Después del handshake **sólo quedan los
  Timestamps**, 12 bytes por segmento.

**Si pregunta…**
- *"¿Para qué `wscale 7`?"* → La ventana son 16 bits, tope 65 535. El factor la
  multiplica por 2⁷ = 128. Se negocia **sólo en el SYN**.
- *"¿Y los Timestamps?"* → Para medir el RTT y para PAWS.

## Paso 11 · 27.e — `SYN_SENT` · David

> **Enunciado — 27.e · parte 1 de 3**
> Chequear los servicios activos y ver los Estados. Generar los estados **SYN_SENT**, TIME_WAIT, FIN_WAIT2, para que sean visibles con la herramienta `ss` o `netstat`.


```bash
# n33
iptables -A INPUT -p tcp --dport 8000 -j DROP
```
```bash
# n34
nc 16.0.5.130 8000 &
ss -tan | grep 8000
kill %1
```
```bash
# n33 — sacar la regla al terminar
iptables -D INPUT -p tcp --dport 8000 -j DROP
iptables -L INPUT -n
```

**Decir:**
- Bloqueamos el puerto con `-j DROP` para que el `SYN` **quede sin respuesta**.
- `SYN-SENT` es el estado del que **abre activamente**.
- El **`Send-Q` en 1** es el SYN esperando confirmación.

## Paso 12 · 27.e — `FIN_WAIT_2` y `CLOSE_WAIT` · David   ⚙ script

> **Enunciado — 27.e · parte 2 de 3**
> Generar los estados SYN_SENT, TIME_WAIT, **FIN_WAIT2**, para que sean visibles con `ss` o `netstat`. ¿En qué estado queda el que hace el cierre activo? ¿Con cuántos segmentos se cerró la conexión? ¿Existen otras variantes de cierre?


```bash
bash /media/sf_tpi/tp3/demo/demo.sh 27e2      # n33, después n34
```

> Del lado de n33 va un one-liner de Python de ~200 caracteres con comillas
> anidadas. En vivo es injugable: por eso va por script.

**Decir:**
- n34 mandó su FIN y se lo confirmaron, pero n33 sigue dormido sin cerrar: n34
  queda en **`FIN-WAIT-2`**.
- El **mismo socket desde n33 figura `CLOSE-WAIT`**: recibió el FIN y no cerró
  el suyo.
- Verlos a la vez muestra que **el cierre es independiente en cada sentido**.
- **No es "el cliente":** es **el extremo que hace el cierre activo**. Acá
  coincide, pero no tiene por qué.

## Paso 13 · 27.e — `TIME_WAIT` y el 2MSL · David   ⏱ 60 s · ⚙ script

> **Enunciado — 27.e · parte 3 de 3**
> Generar los estados SYN_SENT, **TIME_WAIT**, FIN_WAIT2. Investigar el valor del 2MSL en la plataforma sobre la cual está haciendo los tests.


> **Avisarlo ANTES de que arranque:** *"ahora se queda un minuto en silencio, y
> ese minuto es justamente lo que estamos midiendo."*

```bash
bash /media/sf_tpi/tp3/demo/demo.sh 27e3      # n33, después n34
```

**Decir mientras espera:**
- El que cierra activamente **retiene el socket 2MSL** antes de liberarlo.
- **¿Para qué?** Si el último ACK se pierde, el otro retransmite su FIN y este
  **todavía está ahí para contestarlo**. Si lo liberara, respondería un `RST`.
- En Linux son **60 s fijos en el kernel** (`TCP_TIMEWAIT_LEN`), **no
  configurables por sysctl**.
- **La trampa:** `net.ipv4.tcp_fin_timeout` **no es el 2MSL** — es el timeout de
  `FIN_WAIT_2`.
- Por eso la única forma de medirlo es **cronometrarlo**, que es lo que está
  haciendo ahora.

**Se ve:** `TIME_WAIT duro 61 segundos` → 60 reales + 1 del bucle.

**Si pregunta…**
- *"¿Por qué `SO_REUSEADDR`?"* → Para poder relanzar el servidor sin esperar que
  expire el `TIME_WAIT` de la conexión anterior.

## Paso 14 · 27.f — Puerto cerrado · David   📡 `tcp.port == 9999`

> **Enunciado — 27.f**
> Intentar generar conexiones a un puerto donde no existe un proceso esperando recibir datos. ¿Cómo notifica TCP de este hecho (ver flags)?


El enunciado pide **ver los flags**, así que conviene Wireshark: muestra el
`RST` y el `ACK` como bits con nombre en lugar del `[R.]` de `tcpdump`.

Arrancar Wireshark en **n33** con el filtro de arriba, y después:

```bash
# n34
nc -v 16.0.5.130 9999
```

**Se ve:** `Connection refused` en el acto, y **exactamente dos paquetes**.
Seleccionar el segundo y desplegar *Flags*: `Reset: Set` y `Acknowledgment: Set`.

**Decir:**
- **`RST, ACK`**: el ACK acusa recibo del SYN (`ack = seq + 1`) y el **RST
  aborta** el intento sin iniciar el handshake.
- Llega en el **mismo microsegundo** y con **`win 0`**: no abre ventana porque no
  hay conexión que abrir.
- **Contraste con el paso 3:** en UDP el aviso era un ICMP de capa de red; acá es
  el **propio TCP** el que rechaza, dentro del protocolo.

## Paso 15 · 27.g — Control de FLUJO · Matías   ⏱ ~30 s   📡 `tcp.analysis.zero_window || tcp.analysis.window_update`

> **Enunciado — 27.g**
> Modificar los ejemplos para que se active el control de flujo.


```bash
# n33
python3 /media/sf_tpi/tp3/src/tcp_recv.py 8000 /tmp/file-out --lento
sha256sum /tmp/file-out
```
```bash
# n34
python3 /media/sf_tpi/tp3/src/tcp_send.py 16.0.5.130 8000 /tmp/file-in
```

**Decir mientras corre:**
- El receptor tiene buffer chico (`SO_RCVBUF`) y lee despacio a propósito.
  **Tarda 30 s porque lo frena el receptor, no el enlace.**
- Secuencia: la ventana baja → **`ZeroWindow`** (`Win=0`) → el emisor para y manda
  **`ZeroWindowProbe`** → **`Window Update`** y se reanuda. Y otra vez.
- **El probe evita un bloqueo mutuo:** si el emisor esperara pasivo y el ACK que
  reabre la ventana se perdiera, la conexión quedaría muerta.
- Quien frena es el **receptor**, explícitamente, con el campo `Window`: **`rwnd`**.
- **Detalle:** pedimos `SO_RCVBUF = 2048` y anuncia ~1460. El kernel **se queda
  una parte** para estructuras internas.

**Gráfico:** *Statistics → TCP Stream Graphs → Window Scaling*, sentido
**n34 → n33**. Si sale plano, **Switch Direction**.

**Si pregunta…**
- *"¿Cuánto tardó el emisor?"* → Ojo: el emisor **termina antes** que la
  transferencia. `sendall()` vuelve apenas los bytes entran en el buffer de envío
  del socket. **La duración se midió sobre la captura**, no con `time`.
- *"¿El campo Window lleva `cwnd`?"* → **Nunca.** Lleva `rwnd`. `cwnd` es del
  emisor y no viaja por la red: se infiere.

## Paso 16 · 27.h — Control de CONGESTIÓN · Matías   📡 `tcp.analysis.flags`

> **Enunciado — 27.h**
> Ver qué sucede si se agrega pérdida a alguno de los enlaces por los cuales pasa el tráfico. ¿Qué control de TCP se debería activar?


```bash
# n33
python3 /media/sf_tpi/tp3/src/tcp_recv.py 8000 /tmp/file-out
sha256sum /tmp/file-out
```
```bash
# n34
tc qdisc add dev eth0 root netem loss 20%
python3 /media/sf_tpi/tp3/src/tcp_send.py 16.0.5.130 8000 /tmp/file-in
tc qdisc del dev eth0 root
```

**Decir:**
- **El hash coincide igual.** Con 20 % de pérdida TCP entrega el archivo exacto.
  **Comparar en voz alta con el paso 5:** mismo escenario, UDP entregaba basura.
- Se activa el control de **congestión**, no el de flujo: el receptor lee a full y
  **nunca baja su ventana**. Lo que cambió es la pérdida.
- Dos formas de detectarla: **3 ACK duplicados** → Fast Retransmit,
  `ssthresh = cwnd/2`, `cwnd = ssthresh`; **timeout (RTO)** → `cwnd = 1` y Slow Start.
- **El hallazgo:** con **5 %** no se nota en tiempo — Fast Retransmit absorbe todo
  y se paga **en segmentos** (151 en vez de 139). Recién al **20 %** vencen RTOs y
  la transferencia salta de **4 ms a ~1 s**.

**Gráfico:** *Time Sequence (Stevens)* — las **mesetas planas de ~200 ms** son RTOs
vencidos; 200 ms es el RTO mínimo de Linux.

**Cierre de todo:**
> *"El emisor manda como máximo `min(cwnd, rwnd)`. En el paso 15 el que limitaba
> era `rwnd`, acá es `cwnd`. Dos controles distintos: uno protege al receptor, el
> otro a la red."*

---

## Si algo falla

| Síntoma | Qué hacer |
|---|---|
| Queda colgado | `Ctrl+C`, después `bash /media/sf_tpi/tp3/demo/demo.sh limpiar` |
| `Address already in use` | `bash /media/sf_tpi/tp3/demo/demo.sh limpiar` y repetir |
| Transferencia rarísima de lenta | Quedó un `netem`: `bash /media/sf_tpi/tp3/demo/demo.sh limpiar` |
| El paso 10 no captura nada | Falta correr el paso 9 |
| Wireshark sale plano | Estás viendo el sentido sin datos: **Switch Direction** |
| Menú de gráficos en gris | Seleccioná primero un paquete TCP |
| `No such file or directory` | Ver que exista `/media/sf_tpi/tp3/src/`: si no, la compartida no está montada |
| Cualquier cosa rara | `bash /media/sf_tpi/tp3/demo/demo.sh chequeo` en los dos nodos |

## Dónde arrancar Wireshark

En el canvas de CORE: **botón derecho sobre el nodo → Wireshark → eth0**.
**No** buscar la interfaz `veth…` a mano: el nombre cambia en cada sesión.

Son **8 pasos** con Wireshark: **3, 5, 6, 7, 10, 14, 15 y 16**.

| Paso | Capturar en | Filtro |
|---|---|---|
| 3 | n34 | `udp \|\| icmp` |
| 5 | **n33** | `udp.port == 8000` |
| 6 | n34 | `udp.port == 8000` |
| 7 | n34 | `tcp.port == 8000` |
| 10 | **n34** | `tcp.port == 7 \|\| tcp.port == 9` |
| 14 | n33 | `tcp.port == 9999` |
| 15 | n34 | `tcp.analysis.zero_window \|\| tcp.analysis.window_update` |
| 16 | n34 | `tcp.analysis.flags` |

## Lo que falta, decirlo nosotros al principio

Nada del enunciado. El informe tiene los 12 incisos respondidos y las
conclusiones escritas. Queda sólo armar la carpeta `Entrega/` con el PDF.
