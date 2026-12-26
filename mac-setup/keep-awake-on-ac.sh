#!/bin/bash
# Demonio (root, vía LaunchDaemon): con cargador, el Mac no duerme ni con
# la tapa cerrada (disablesleep 1) para poder entrar por Tailscale /
# MacRemote; en batería vuelve al comportamiento normal (disablesleep 0),
# para que en la mochila duerma y no se caliente ni se coma la batería.
set -u
last=""
while true; do
  if pmset -g ps | grep -q "AC Power"; then
    state="ac"
  else
    state="battery"
  fi
  if [ "$state" != "$last" ]; then
    if [ "$state" = "ac" ]; then
      pmset -a disablesleep 1
    else
      pmset -a disablesleep 0
    fi
    last="$state"
  fi
  sleep 20
done
