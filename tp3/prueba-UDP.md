# Inciso A - Envio/Recepcion mediante API socket UDP

## Preparación

En CORE, abrir una terminal en cada nodo:
- n33: servidor/receptor.
- n34: cliente/emisor.

En n34, preparar el archivo de prueba:

```bash
echo "Prueba UDP de n34 a n33" > /tmp/file-in
cat /tmp/file-in
sha256sum /tmp/file-in
```

## Ejecutar el servidor en n33

En la terminal de n33, ejecutar el script receptor udp_recv.py:

```bash
python3 /tmp/udp_recv.py 8000 /tmp/file-out
```

Dejar esa terminal abierta. Debe aparecer un mensaje similar a:
`escuchando UDP en el puerto 8000...`

## Enviar el archivo desde n34

En la terminal de n34:

```bash
python3 /home/redes/redes2/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in

Resultado esperado:
enviados 24 bytes a 16.0.5.130:8000
```

## Comprobar la recepción en n33

En la terminal de n33, el servidor debe informar algo similar a:
recibidos 24 bytes de 16.0.0.10 -> /tmp/file-out


Luego, en n33:
```bash
cat /tmp/file-out
sha256sum /tmp/file-out
```

El contenido debe ser:
`Prueba UDP de n34 a n33`
Y el hash debe coincidir con el calculado en n34

# Inciso B - Envio y Recepcion con herramienta netcat

# Envio con Netcat

## Preparar el archivo en n34
```bash
echo "Prueba UDP de n34 a n33" > /tmp/file-in
cat /tmp/file-in
sha256sum /tmp/file-in
```
Anotar el hash original para compararlo luego.

## Ejecutar el receptor Python en n33
```bash
python3 /home/redes/redes2/tp3/src/udp_recv.py 8000 /tmp/file-out
```
Dejarlo escuchando.

## Enviar con netcat desde n34
```bash
cat /tmp/file-in | nc -u 16.0.5.130 8000
```
- `cat /tmp/file-in`: lee el archivo.
- `|`: conecta la salida de cat con la entrada de netcat.
- `nc -u`: transmite los datos mediante UDP.

La terminal puede quedar esperando. Esto no significa necesariamente que los datos no se hayan enviado.
Presionar `Ctrl + C` en la terminal de n34 y, si el servidor continúa esperando, también en n33.

## Verificar el archivo en n33
```bash
cat /tmp/file-out
sha256sum /tmp/file-out
```

El hash debe coincidir con el del archivo original

# Recepción con Netcat

## Ejecutar recepción con netcat en n33

En el nodo n33:
```bash
nc -u -l 8000 > /tmp/file-out
```

- `nc -u`: recibe los datos mediante UDP.
- `-l`: modo escucha, es decir, espera recibir datos.
- `> /tmp/file-out`: guarda lo recibido en ese archivo.


## Envío con Python desde n34

```bash
python3 /home/redes/redes2/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

Como UDP no tiene un mecanismo propio de cierre de conexión ni de fin de archivo, netcat puede permanecer esperando nuevos datagramas.
Cuando se haya comprobado la transmision los datos, interrumpí el proceso de netcat en n33 con: `Ctrl + C`.


## Verificar el archivo recibido

En n33:
```bash
cat /tmp/file-out
sha256sum /tmp/file-out
```

Comparar el hash con el archivo original de n34:
```bash
sha256sum /tmp/file-in
```

Si ambos hashes coinciden, el contenido recibido es idéntico al original.

# Inciso C — Envio sin server escuchando, `ss`/`netstat` y pérdida de paquetes en enlace

En n33, verificá que no haya un servidor escuchando:
```bash
ss -lunp | grep 8000
```

Si no aparece nada, el puerto no tiene un socket UDP asociado que esté escuchando.

## Prueba 1 — Enviar datos antes de que el servidor esté activo

**Objetivo**: observar cómo se comporta el stack TCP/IP cuando se envían datagramas UDP a un puerto sin servidor.

### Paso 1. Capturar el tráfico en n34

En una terminal de n34, ejecutá:
```bash
sudo tcpdump -ni any 'udp port 8000 or icmp'
```

Esto permite observar los datagramas UDP enviados y, si aparece, el mensaje ICMP de error de respuesta.

### Paso 2. Enviar el archivo desde n34

En otra terminal de n34:
```bash
python3 /home/redes/redes2/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in
```

### Paso 3. Observar el resultado

Anotá:
- Qué informa el programa Python.
- Si tcpdump muestra los datagramas UDP.
- Si aparece un mensaje ICMP, por ejemplo Destination Unreachable o Port Unreachable.

*Interpretación*: UDP no establece una conexión antes de enviar. Por eso, el cliente puede informar que envió los datos aunque el servidor no esté activo. Si el destino está alcanzable y el puerto está cerrado, el sistema operativo puede generar un ICMP indicando que el puerto es inaccesible. No necesariamente ese error se refleja inmediatamente en el programa emisor.

*Captura: terminal del cliente con el envío y terminal de tcpdump mostrando UDP/ICMP.*

## Prueba 2 — Comparar los sockets de Python y netcat

### Paso 1. Servidor Python UDP

En n33, iniciá el servidor:
```bash
python3 /home/redes/redes2/tp3/src/udp_recv.py 8000 /tmp/file-out
```

En otra terminal de n33:
```bash
ss -lunp
# ó
netstat -anu
```

Buscá el puerto 8000. Debería aparecer una línea similar a:
`UNCONN  0  0  0.0.0.0:8000  0.0.0.0:*`

El estado `UNCONN` indica que el socket UDP no está conectado a un extremo remoto específico. Es normal en UDP.


### Paso 2. Servidor netcat UDP

Detené el servidor Python y ejecutá en n33:
```bash
nc -u -l 8000 > /tmp/file-out
```

En otra terminal de n33:
```bash
ss -lunp
# ó
netstat -anu
```

Observá si netcat aparece asociado al puerto 8000 y qué estado muestra.

Comparación a registrar:

|Programa|Protocolo|Estado esperado|
|---|---|---|
|Servidor Python|UDP|UNCONN|
|Netcat con -u|UDP|Generalmente UNCONN|

*Capturas: ss -lunp con Python y luego con netcat, mostrando el puerto 8000.*

## Prueba 3 — Agregar pérdida de paquetes a un enlace

**Objetivo**: observar qué sucede con los datagramas UDP cuando se pierden paquetes en el camino entre n34 y n33.

Vamos a introducir pérdida artificial mediante tc y netem.

### Paso 1. Aplicar pérdida artificial

En n34, aplicamos pérdida al enlace eth0:
```bash
sudo tc qdisc add dev eth0 root netem loss 30%
```

Esto configura una pérdida aleatoria aproximada del 30 % de los paquetes que salen por esa interfaz.

Verificá la configuración:
```bash
tc qdisc show dev eth0
```

Debería aparecer una línea indicando loss 30%.

### Paso 2. Volver a probar la conectividad

```bash
ping -c 20 16.0.5.130
```

Compará los resultados con la prueba anterior. Es esperable que aumente la pérdida, aunque el porcentaje observado puede variar por el carácter aleatorio de la configuración.

### Paso 3. Transferir un archivo mediante UDP

Para que la pérdida sea más visible, se genera un archivo de prueba más grande en n34:

```bash
dd if=/dev/urandom of=/tmp/file-in-loss bs=1024 count=100
```
*Archivo de 100kB rellenado con contenido aleatorio*

Antes de la transferencia, calculá su hash:
```bash
sha256sum /tmp/file-in-loss
```

En n33, iniciá el servidor Python con un archivo de salida nuevo:
```bash
python3 /home/redes/redes2/tp3/src/udp_recv.py 8000 /tmp/file-out-loss
```

En n34, enviá el archivo:
```bash
python3 /home/redes/redes2/tp3/src/udp_send.py 16.0.5.130 8000 /tmp/file-in-loss
```

Si se pierde algún datagrama que contiene datos, el archivo recibido puede quedar incompleto o tener un contenido diferente.

Como el programa utiliza un datagrama vacío para indicar el fin de archivo, también podría perderse ese datagrama. En ese caso, el servidor puede quedarse esperando; interrumpirlo con Ctrl+C una vez terminada la prueba.

En n33, verificar:

```bash
sha256sum /tmp/file-out-loss
```

Comparar el hash con el original.

*Interpretación*: UDP no realiza retransmisiones automáticas. Si un datagrama se pierde durante la transferencia, el protocolo no garantiza que vuelva a enviarse. Por eso, el archivo recibido puede diferir del original.

### Paso 4. Restaurar la interfaz

Al terminar, quitar la configuración de pérdida:

```bash
sudo tc qdisc del dev eth0 root

# Verificar que se haya eliminado:
tc qdisc show dev eth0
```

*Capturas: ruta hacia n33, configuración de netem, ping antes/después y hashes de los archivos.*

# Inciso D — Captura datagrama UDP

De la captura observar:

|Campo|Qué representa|
|---|---|
|IP origen|Dirección del emisor|
|IP destino|Dirección del receptor|
|Protocol|17 (UDP) en IPv4|
|UDP Source Port|Puerto de origen|
|UDP Destination Port|Puerto de destino (8000)|
|UDP Length|Longitud de cabecera UDP más datos|
|UDP Checksum|Verificación de integridad del datagrama|

La cabecera UDP tiene 8 bytes y contiene cuatro campos: puerto origen, puerto destino, longitud y checksum.