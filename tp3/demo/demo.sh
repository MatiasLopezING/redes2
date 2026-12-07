#!/bin/bash
# Demo TP3 - Capa de Transporte
#
#   Se corre DENTRO de una terminal de un nodo de CORE (n33 o n34):
#       bash /media/sf_tpi/tp3/demo/demo.sh <inciso>
#
#   REGLA: siempre primero en n33, despues en n34.
#   El script detecta solo en que nodo esta y hace la parte que le toca.
#
#   Incisos: 26c2  27c  27e2  27e3
#   Ayudas:  chequeo   limpiar   lista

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

chequeo)
  t "Chequeo previo en $YO"
  fallo=0
  v(){ if eval "$2" >/dev/null 2>&1; then printf '   \033[0;32mOK\033[0m   %s\n' "$1"
       else printf '   \033[1;31mMAL\033[0m  %s\n' "$1"; fallo=$((fallo+1)); fi; }

  n "Programas del TP:"
  for f in udp_send.py udp_recv.py tcp_send.py tcp_recv.py; do
    v "$f" "[ -f $SRC/$f ]"; done

  n "Herramientas:"
  for h in python3 nc tcpdump tc ss; do v "$h" "command -v $h"; done
  v "inetd (solo lo usa n34)" "command -v inetd"

  n "Red:"
  v "eth0 tiene IP" "ip -4 addr show eth0 | grep -q inet"
  if [ $YO = n33 ]; then v "llego a n34 ($IP34)" "ping -c1 -W2 $IP34"
                    else v "llego a n33 ($IP33)" "ping -c1 -W2 $IP33"; fi

  n "Estado limpio:"
  v "sin netem en eth0" "! tc qdisc show dev eth0 | grep -q netem"
  v "sin reglas en iptables" "! iptables -S INPUT | grep -q 8000"
  v "sin procesos del TP colgados" "! pgrep -f '(udp|tcp)_recv.py'"

  n "Escritura:"
  v "puedo escribir en mi directorio ($PWD)" "touch .probe && rm -f .probe"

  ip -4 addr show eth0 | awk '/inet /{print "   mi IP: "$2}'
  echo "   mi directorio: $PWD"
  if [ $fallo -eq 0 ]; then ok "Todo en orden en $YO."
  else printf '\n\033[1;31m%s cosa(s) mal. Revisar antes de empezar.\033[0m\n' "$fallo"; exit 1; fi ;;

lista)
  sed -n '/Incisos:/,/Ayudas:/p' "$0" | sed 's/^#//' ;;

limpiar)
  ok "Limpio: sin procesos colgados, sin netem, sin reglas de iptables."
  x "tc qdisc show dev eth0"
  x "iptables -L INPUT -n" ;;

# ---------------------------------------------------------------- 26 UDP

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

# ---------------------------------------------------------------- 27 TCP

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

*) echo "Inciso desconocido: $1"; sed -n '/Incisos:/,/Ayudas:/p' "$0" | sed 's/^#//'; exit 1 ;;
esac
