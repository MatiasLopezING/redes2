#!/bin/bash
# Demo TP3 - Capa de Transporte
#
#   Se corre DENTRO de una terminal de un nodo de CORE (n33 o n34):
#       bash /media/sf_tpi/tp3/demo/demo.sh <inciso>
#
#   REGLA: siempre primero en n33, despues en n34.
#   El script detecta solo en que nodo esta y hace la parte que le toca.
#
#   Incisos: 26a 26b1 26b2 26c1 26c2 26c3 26d
#            27a 27b1 27b2 27c 27d 27e1 27e2 27e3 27f 27g 27h
#   Ayudas:  limpiar   lista

set -u
SRC=/media/sf_tpi/tp3/src
IP33=16.0.5.130
IP34=16.0.0.10
YO=$(hostname)

t(){ printf '\n\033[1;36m%s\033[0m\n' "$*"; }
n(){ printf '\033[0;37m   %s\033[0m\n' "$*"; }
x(){ printf '\033[0;33m$ %s\033[0m\n' "$*"; eval "$*"; }
ws(){ printf '\n\033[1;35m>>> WIRESHARK: %s\033[0m\n' "$*"
      printf '\033[1;35m    (en el canvas de CORE: boton derecho sobre %s -> Wireshark -> eth0)\033[0m\n' "$YO"
      read -r -p "    [Enter cuando este capturando] "; }
ok(){ printf '\n\033[1;32m%s\033[0m\n' "$*"; }
otro(){ printf '\n\033[1;32m>>> Ahora corre en %s:  bash %s %s\033[0m\n' "$1" "$0" "$2"; }
nada(){ printf '\n\033[0;37m(%s no participa de este inciso)\033[0m\n' "$YO"; }

limpiar(){
  pkill -f udp_recv.py >/dev/null 2>&1
  pkill -f tcp_recv.py >/dev/null 2>&1
  pkill -x nc          >/dev/null 2>&1
  pkill -x tcpdump     >/dev/null 2>&1
  tc qdisc del dev eth0 root                        >/dev/null 2>&1
  iptables -D INPUT -p tcp --dport 8000 -j DROP     >/dev/null 2>&1
  sleep 0.3
  return 0
}

archivo(){   # archivo <bytes>
  head -c "$1" /dev/urandom > /tmp/file-in
  printf '   archivo de prueba: %s bytes\n' "$1"
  x "sha256sum /tmp/file-in"
}

[ $# -eq 1 ] || { sed -n '2,15p' "$0"; exit 1; }
[ "$YO" = n33 ] || [ "$YO" = n34 ] || {
  echo "ERROR: esto se corre dentro de n33 o n34, no en $YO"; exit 1; }

limpiar

case "$1" in

lista)
  sed -n '/Incisos:/,/Ayudas:/p' "$0" | sed 's/^#//' ;;

limpiar)
  ok "Limpio: sin procesos colgados, sin netem, sin reglas de iptables."
  x "tc qdisc show dev eth0"
  x "iptables -L INPUT -n" ;;

# ---------------------------------------------------------------- 26 UDP

26a) t "26.a - Transferencia de un archivo por UDP"
  if [ $YO = n33 ]; then
    n "Receptor. Termina solo cuando llega el datagrama vacio de fin."
    otro n34 26a
    x "python3 $SRC/udp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
    ok "El hash tiene que coincidir con el de n34."
  else
    archivo 102400
    x "python3 $SRC/udp_send.py $IP33 8000 /tmp/file-in"
    ok "Comparar este hash con el que imprime n33."
  fi ;;

26b1) t "26.b - Nuestro emisor contra netcat (n34 -> nc en n33)"
  if [ $YO = n33 ]; then
    n "netcat escucha 20 s. Arranca n34 dentro de ese plazo."
    otro n34 26b1
    x "timeout 20 nc -u -l 8000 > /tmp/file-out"
    x "sha256sum /tmp/file-out"
  else
    archivo 102400
    x "python3 $SRC/udp_send.py $IP33 8000 /tmp/file-in"
  fi ;;

26b2) t "26.b - netcat contra nuestro receptor (nc en n34 -> n33)"
  if [ $YO = n33 ]; then
    n "OJO: netcat NO manda nuestra marca de fin (datagrama vacio),"
    n "asi que el receptor nunca se entera de que termino. Lo cortamos a los 15 s."
    n "Eso mismo es el punto: UDP no tiene fin de flujo."
    otro n34 26b2
    x "timeout 15 python3 $SRC/udp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
  else
    archivo 102400
    x "cat /tmp/file-in | nc -u -w2 $IP33 8000"
    ok "Enviado. El hash en n33 tiene que coincidir igual."
  fi ;;

26c1) t "26.c - Enviar a un puerto sin servidor: ICMP Port Unreachable"
  if [ $YO = n33 ]; then
    nada; n "Asegurate de que NO haya nada escuchando en el 8000:"
    x "ss -u -a -n | grep 8000 || echo '  (nada escuchando: perfecto)'"
  else
    ws "filtro:  udp || icmp"
    archivo 64
    x "python3 $SRC/udp_send.py $IP33 8000 /tmp/file-in"
    ok "sendto() NO fallo: dice 'enviados'. El error vuelve por ICMP 3/3,"
    ok "y hay UN ICMP por cada datagrama (el de datos y el de fin)."
  fi ;;

26c2) t "26.c - Estados en ss: nuestro receptor vs netcat"
  if [ $YO = n33 ]; then
    n "UDP no tiene estados de conexion. Los dos se ven igual: UNCONN."
    x "python3 $SRC/udp_recv.py 8000 /tmp/file-out & sleep 1"
    x "ss -u -a -n | grep -E 'State|8000'"
    x "pkill -f udp_recv.py; sleep 1"
    t "Lo mismo con netcat:"
    x "nc -u -l 8000 > /dev/null & sleep 1"
    x "ss -u -a -n | grep -E 'State|8000'"
    x "pkill -x nc"
    t "Y asi se ve TCP, para comparar:"
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out & sleep 1"
    x "ss -t -a -n | grep -E 'State|8000'"
    x "pkill -f tcp_recv.py"
    ok "UDP: solo UNCONN. TCP: LISTEN, y durante una conexion ESTAB,"
    ok "FIN-WAIT, TIME-WAIT. Esa es la diferencia que pide el enunciado."
  else
    nada; n "Este inciso es todo en n33."
  fi ;;

26c3) t "26.c - Perdida en el enlace: UDP no reacciona"
  if [ $YO = n33 ]; then
    otro n34 26c3
    x "python3 $SRC/udp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
    ok "Llegaron MENOS bytes y el hash NO coincide. Nadie aviso."
  else
    x "tc qdisc add dev eth0 root netem loss 30%"
    x "tc qdisc show dev eth0"
    archivo 102400
    x "python3 $SRC/udp_send.py $IP33 8000 /tmp/file-in"
    ok "El emisor dice 'enviados 102400': para el, todo salio bien."
    x "tc qdisc del dev eth0 root"
  fi ;;

26d) t "26.d - Formato del datagrama UDP y su encapsulacion en IP"
  if [ $YO = n33 ]; then
    otro n34 26d
    x "timeout 30 python3 $SRC/udp_recv.py 8000 /tmp/file-out"
  else
    ws "filtro:  udp.port == 8000"
    n "Mandamos 24 bytes para que la cuenta de cabeceras quede a la vista."
    x "head -c 24 /dev/urandom > /tmp/file-in"
    x "python3 $SRC/udp_send.py $IP33 8000 /tmp/file-in"
    ok "En Wireshark, abrir el datagrama de datos y mostrar:"
    ok "   UDP Length = 32   (24 datos + 8 de cabecera UDP)"
    ok "   IP Total Length = 52   (32 + 20 de cabecera IP)"
    ok "   frame = 66 bytes       (52 + 14 de Ethernet)"
    ok "   IP Protocol = 17 (UDP)"
    ok "Y el ultimo datagrama, Len=0: es la marca de fin, 42 bytes de frame."
  fi ;;

# ---------------------------------------------------------------- 27 TCP

27a) t "27.a - Sesion TCP completa: apertura, transferencia y cierre"
  if [ $YO = n33 ]; then
    otro n34 27a
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
  else
    ws "filtro:  tcp.port == 8000"
    archivo 200000
    x "python3 $SRC/tcp_send.py $IP33 8000 /tmp/file-in"
    ok "En Wireshark mostrar las tres fases:"
    ok "   apertura: SYN / SYN,ACK / ACK  (con MSS=1460 y SACK_PERM)"
    ok "   cierre:   3 segmentos, porque n33 junta su ACK con su FIN"
    ok "   el FIN consume numero de secuencia: Seq=200001, Ack=200002"
  fi ;;

27b1) t "27.b - Nuestro emisor contra netcat (n34 -> nc en n33)"
  if [ $YO = n33 ]; then
    otro n34 27b1
    x "nc -N -l 8000 > /tmp/file-out"
    x "sha256sum /tmp/file-out"
  else
    archivo 200000
    x "python3 $SRC/tcp_send.py $IP33 8000 /tmp/file-in"
  fi ;;

27b2) t "27.b - netcat contra nuestro receptor (nc en n34 -> n33)"
  if [ $YO = n33 ]; then
    otro n34 27b2
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
    ok "Aca si termina solo: el -N de netcat manda el FIN, y el FIN"
    ok "hace que recv() devuelva vacio. Es la diferencia con UDP."
  else
    archivo 200000
    x "cat /tmp/file-in | nc -N $IP33 8000"
  fi ;;

27c) t "27.c - inetd como super servidor en n34"
  if [ $YO = n33 ]; then
    nada; n "Este inciso es todo en n34."
  else
    n "La config va en el directorio del nodo: /tmp es compartido con la VM"
    n "y no se puede escribir desde el namespace."
    x "which inetd"
    cat > inetd.conf <<'EOF'
echo     stream tcp nowait root internal
echo     dgram  udp wait   root internal
discard  stream tcp nowait root internal
discard  dgram  udp wait   root internal
daytime  stream tcp nowait root internal
daytime  dgram  udp wait   root internal
EOF
    x "cat inetd.conf"
    x "pkill -x inetd; sleep 0.3; inetd \"\$PWD/inetd.conf\"; sleep 0.5"
    x "ss -atunp | grep -E ':7 |:9 |:13 '"
    ok "Seis sockets (7, 9 y 13 en TCP y UDP) atendidos por UN solo proceso."
  fi ;;

27d) t "27.d - Conexion desde n33 a discard (9) y a echo (7)"
  n "OJO: aca los roles se dan vuelta. El servidor es n34."
  if [ $YO = n34 ]; then
    n "Requiere el inciso 27c corrido antes (inetd levantado)."
    x "ss -atunp | grep -E ':7 |:9 ' || echo '  FALTA: corre antes 27c'"
    otro n33 27d
    t "discard (puerto 9):"
    x "timeout 20 tcpdump -l -i eth0 -n tcp port 9"
    t "echo (puerto 7):"
    x "timeout 20 tcpdump -l -i eth0 -n tcp port 7"
    ok "discard: 8 segmentos (3 + datos + ACK + 3), sin respuesta."
    ok "echo:   10 segmentos, porque devuelve los datos en un segmento propio."
    ok "Opciones del SYN: mss 1460, sackOK, TS, wscale 7."
  else
    n "Mandamos a discard y despues a echo. Esperar el prompt de n34."
    read -r -p "    [Enter cuando n34 este capturando el puerto 9] "
    x "echo 'Hola discard' | nc -N $IP34 9"
    read -r -p "    [Enter cuando n34 este capturando el puerto 7] "
    x "echo 'Hola echo' | nc -N $IP34 7"
    ok "En echo vuelve el texto; en discard no vuelve nada."
  fi ;;

27e1) t "27.e - Estado SYN_SENT"
  if [ $YO = n33 ]; then
    x "iptables -A INPUT -p tcp --dport 8000 -j DROP"
    ok "Puerto 8000 bloqueado: el SYN de n34 se va a quedar sin respuesta."
    otro n34 27e1
    read -r -p "    [Enter para sacar la regla cuando n34 haya terminado] "
    x "iptables -D INPUT -p tcp --dport 8000 -j DROP"
    x "iptables -L INPUT -n"
  else
    x "nc $IP33 8000 & sleep 1"
    x "ss -tan | grep 8000"
    ok "SYN-SENT. El Send-Q en 1 es el SYN esperando confirmacion."
    x "pkill -x nc"
  fi ;;

27e2) t "27.e - Estado FIN_WAIT_2 (y CLOSE_WAIT del otro lado)"
  if [ $YO = n33 ]; then
    n "Servidor que recibe y se duerme 60 s sin cerrar."
    otro n34 27e2
    x "python3 -c 'import socket,time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind((\"\",8000)); s.listen(1); c,_=s.accept(); print(c.recv(1024)); print(\"ahora mira ss en n34\"); time.sleep(60)' &"
    sleep 2
    read -r -p "    [Enter cuando n34 haya mandado] "
    x "ss -tan | grep 8000"
    ok "Desde n33 el mismo socket se ve como CLOSE-WAIT:"
    ok "es el lado que recibio el FIN y todavia no cerro el suyo."
  else
    x "echo Hola | nc -N $IP33 8000 & sleep 1"
    x "ss -tan | grep 8000"
    ok "FIN-WAIT-2: n34 ya mando su FIN y espera el de n33."
  fi ;;

27e3) t "27.e - Estado TIME_WAIT y medicion del 2MSL"
  if [ $YO = n33 ]; then
    otro n34 27e3
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out"
  else
    n "Despues de la transferencia el script cronometra el TIME-WAIT."
    n "Son unos 60 segundos de silencio: es el resultado, no esta colgado."
    archivo 200000
    x "python3 $SRC/tcp_send.py $IP33 8000 /tmp/file-in"
    t0=$(date +%s)
    x "ss -tan | grep 8000"
    while ss -tan | grep -q TIME-WAIT; do sleep 1; done
    ok "TIME_WAIT duro $(( $(date +%s) - t0 )) segundos."
    ok "En Linux el 2MSL esta fijo en 60 s en el kernel (TCP_TIMEWAIT_LEN)."
    ok "No se lee de tcp_fin_timeout: ese es el timeout de FIN_WAIT_2."
  fi ;;

27f) t "27.f - Conexion a un puerto sin proceso escuchando"
  if [ $YO = n33 ]; then
    n "Capturamos 20 s en un puerto donde no hay nada."
    otro n34 27f
    x "timeout 20 tcpdump -i eth0 -n tcp port 9999"
    ok "Dos paquetes por intento: el SYN, y el RST,ACK que lo rechaza."
  else
    read -r -p "    [Enter cuando n33 este capturando] "
    x "nc -v $IP33 9999"
    ok "Connection refused, en el acto. TCP avisa con RST,ACK."
  fi ;;

27g) t "27.g - Control de FLUJO (receptor lento)"
  if [ $YO = n33 ]; then
    n "Receptor en modo lento: buffer chico y pausa entre lecturas."
    otro n34 27g
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out --lento"
    x "sha256sum /tmp/file-out"
  else
    ws "filtro:  tcp.analysis.zero_window || tcp.analysis.window_update"
    n "Tarda unos 25-30 s: lo limita el receptor, no el enlace."
    archivo 200000
    x "python3 $SRC/tcp_send.py $IP33 8000 /tmp/file-in"
    ok "En Wireshark mostrar: ZeroWindow -> ZeroWindowProbe -> Window Update."
    ok "Y el grafico Statistics > TCP Stream Graphs > Window Scaling,"
    ok "en el sentido n34 -> n33 (el que lleva bytes)."
    ok "Quien frena es el RECEPTOR, con el campo Window. Eso es rwnd."
  fi ;;

27h) t "27.h - Control de CONGESTION (perdida en el enlace)"
  if [ $YO = n33 ]; then
    otro n34 27h
    x "python3 $SRC/tcp_recv.py 8000 /tmp/file-out"
    x "sha256sum /tmp/file-out"
    ok "El hash COINCIDE igual: TCP recupero todo lo que se perdio."
  else
    ws "filtro:  tcp.analysis.flags"
    x "tc qdisc add dev eth0 root netem loss 20%"
    archivo 200000
    x "python3 $SRC/tcp_send.py $IP33 8000 /tmp/file-in"
    x "tc qdisc del dev eth0 root"
    ok "En Wireshark: Retransmission, Fast Retransmission, Dup ACK, Out-Of-Order."
    ok "Y en Time Sequence (Stevens) las mesetas planas de ~200 ms:"
    ok "cada una es un RTO vencido (el minimo de Linux es 200 ms)."
    ok "Se activa el control de CONGESTION, no el de flujo: el receptor"
    ok "lee a full y nunca baja su ventana."
  fi ;;

*) echo "Inciso desconocido: $1"; sed -n '/Incisos:/,/Ayudas:/p' "$0" | sed 's/^#//'; exit 1 ;;
esac
