#!/usr/bin/env bash

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tera_exe="${script_dir}/Binaries/TERA.exe"

if [ ! -f "$tera_exe" ]; then
  echo "ERROR: No se encontro TERA.exe en $tera_exe"
  echo "Coloca este script en la carpeta raiz de TERA (donde esta la carpeta Binaries/)"
  read -r -p "Presiona Enter para salir"
  exit 1
fi

power_profile_prev=""
power_profile_changed=0
if command -v powerprofilesctl >/dev/null 2>&1; then
  power_profile_prev="$(powerprofilesctl get 2>/dev/null || true)"
  if powerprofilesctl set performance >/dev/null 2>&1; then
    power_profile_changed=1
    echo "[OK] Power profile: performance activado"
  else
    echo "[--] No se pudo activar performance, usando el actual"
  fi
else
  echo "[--] powerprofilesctl no disponible, usando el perfil actual"
fi

cleanup() {
  if [ "$power_profile_changed" -eq 1 ] && [ -n "$power_profile_prev" ]; then
    powerprofilesctl set "$power_profile_prev" >/dev/null 2>&1 || true
    echo "[OK] Power profile restaurado al anterior"
  fi
}
trap cleanup EXIT

runner_cmd=()
if [ -n "${TERA_RUNNER:-}" ]; then
  runner_cmd+=("$TERA_RUNNER")
  if [ -n "${TERA_RUNNER_ARGS:-}" ]; then
    read -r -a runner_args <<< "$TERA_RUNNER_ARGS"
    runner_cmd+=("${runner_args[@]}")
  fi
elif [ -n "${PROTON:-}" ]; then
  runner_cmd+=("$PROTON" run)
elif [ -n "${WINE:-}" ]; then
  runner_cmd+=("$WINE")
elif command -v wine >/dev/null 2>&1; then
  runner_cmd+=(wine)
fi

game_cmd=("${runner_cmd[@]}" "$tera_exe")
if [ "${#runner_cmd[@]}" -eq 0 ]; then
  game_cmd=("$tera_exe")
fi

if command -v gamemoderun >/dev/null 2>&1; then
  game_cmd=(gamemoderun "${game_cmd[@]}")
fi

echo "[..] Iniciando TERA.exe..."
"${game_cmd[@]}" &
launcher_pid=$!

tera_pids=""
waited=0
while [ "$waited" -lt 15000 ]; do
  sleep 0.5
  waited=$((waited + 500))
  tera_pids="$(pgrep -u "$UID" -f "[T]ERA.exe" || true)"
  if [ -n "$tera_pids" ]; then
    break
  fi
  if ! kill -0 "$launcher_pid" >/dev/null 2>&1; then
    break
  fi
done

if [ -n "$tera_pids" ]; then
  for pid in $tera_pids; do
    if renice -n -5 -p "$pid" >/dev/null 2>&1; then
      echo "[OK] Prioridad HIGH aplicada al proceso TERA (PID: $pid)"
    else
      echo "[!!] No se pudo cambiar prioridad para PID $pid"
    fi
  done

  cpu_count="$(nproc 2>/dev/null || echo 1)"
  if [ "$cpu_count" -ge 4 ]; then
    cpu_list="2-$((cpu_count - 1))"
  elif [ "$cpu_count" -ge 2 ]; then
    cpu_list="1-$((cpu_count - 1))"
  else
    cpu_list="0"
  fi

  if command -v taskset >/dev/null 2>&1; then
    for pid in $tera_pids; do
      if taskset -p -c "$cpu_list" "$pid" >/dev/null 2>&1; then
        echo "[OK] CPU affinity aplicada (CPUs: $cpu_list) para PID $pid"
      else
        echo "[!!] Affinity no aplicada para PID $pid"
      fi
    done
  else
    echo "[--] taskset no disponible, affinity no aplicada"
  fi

  echo ""
  echo "TERA corriendo con configuracion optima:"
  echo "  - Power profile : performance"
  echo "  - Prioridad     : HIGH (si el sistema lo permite)"
  echo "  - CPU Cores     : $cpu_list"
  echo ""
  echo "Esperando a que TERA cierre..."
  wait "$launcher_pid" || true
else
  echo "[!!] TERA.exe no aparecio en la lista de procesos dentro de 15 segundos"
  wait "$launcher_pid" || true
fi

echo "Sesion de TERA finalizada."
