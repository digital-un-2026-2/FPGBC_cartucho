# Interfaz principal del grabador. Ejecutar desde la raíz del repositorio.
.DEFAULT_GOAL := help
.NOTPARALLEL:
SHELL := /bin/bash

PYTHON ?= python3
PUERTO ?= /dev/ttyACM0
PERFIL ?= cartucho
ROM ?=
SALIDA ?=
TAMANO ?= 8388608
TODO ?= 0
RECUPERADO ?= 0
OSS_CAD_ENV ?= $(HOME)/gitPackages/digital-logic-design-tools/oss-cad-suite-2026-07-24/environment
export PUERTO PERFIL ROM SALIDA TAMANO TODO RECUPERADO OSS_CAD_ENV

.PHONY: help firmware micro firmware-micro compilar-micro fpga compilar-fpga cartucho grabar guardar borrar limpiar restaurar estado dependencias clean seguro validar-opciones

help:
	@printf '%s\n' \
	  'make firmware micro             Compilar e instalar firmware CH32V203 (requiere BOOT0)' \
	  'make compilar-micro              Compilar firmware sin instalar' \
	  'make fpga                       Compilar y cargar diseño en SRAM FPGA' \
	  'make compilar-fpga               Generar bitstream sin conectar hardware' \
	  'make cartucho ROM=ejemplo.bin     Borrar región, programar y verificar' \
	  'make guardar SALIDA=copia.bin     Leer cartucho (nombre opcional)' \
	  'make borrar                     Borrar y verificar los 8 MiB de NOR' \
	  'make restaurar                  Arrancar diseño original por MSPI' \
	  'make estado                     Consultar protocolo y estado de FPGA' \
	  'make dependencias               Instalar dependencias Python' \
	  'make clean                      Eliminar únicamente resultados de compilación' \
	  'Variables: PUERTO, PERFIL, ROM, SALIDA, TAMANO, TODO=1, RECUPERADO=1'

# Nunca reconfigurar mediante estos objetivos si hay una operación NOR incierta.
seguro:
	@test ! -e .operacion_nor_pendiente || { echo 'NOR pendiente: recupera el hardware antes de reconfigurar.' >&2; exit 1; }

# Los dos objetivos solicitados comparten un único prerrequisito (incluso juntos).
firmware micro: firmware-micro
firmware-micro: seguro
	+$(MAKE) -C micro instalar PERFIL="$$PERFIL"

compilar-micro:
	+$(MAKE) -C micro compilar PERFIL="$$PERFIL"

# Reutilizar el Makefile original. Activar OSS CAD solo si se requiere construir.
compilar-fpga:
	+@set -e; if $(MAKE) -C fpga -q all; then exit 0; else rc=$$?; fi; \
	  if [ "$$rc" -ne 1 ]; then exit "$$rc"; fi; \
	  if ! (command -v yosys >/dev/null && command -v nextpnr-himbaechel >/dev/null && command -v gowin_pack >/dev/null); then \
	    test -f "$$OSS_CAD_ENV" || { echo 'Activa OSS CAD Suite o define OSS_CAD_ENV.' >&2; exit 1; }; \
	    source "$$OSS_CAD_ENV"; \
	  fi; \
	  $(MAKE) -C fpga all

fpga: seguro compilar-fpga
	$(PYTHON) micro/pc/fpga_config.py --puerto "$$PUERTO" cargar fpga/build/cart_top.fs

validar-opciones:
	@case "$$TODO" in 0|1) ;; *) echo 'TODO debe ser 0 o 1' >&2; exit 2;; esac; \
	 case "$$RECUPERADO" in 0|1) ;; *) echo 'RECUPERADO debe ser 0 o 1' >&2; exit 2;; esac

# El cliente original valida la ROM, carga FPGA automáticamente y protege la NOR.
# No se elige ninguna ROM por defecto para evitar escrituras accidentales.
cartucho: grabar
grabar: validar-opciones
	@set -e; test -n "$$ROM" || { echo 'Uso: make cartucho ROM=archivo.gbc' >&2; exit 2; }; \
	  args=(); opts=(); [[ "$$RECUPERADO" == 0 ]] || args+=(--recuperado); \
	  [[ "$$TODO" == 0 ]] || opts+=(--todo); \
	  $(PYTHON) pc/cartucho.py --puerto "$$PUERTO" "$${args[@]}" grabar "$${opts[@]}" -- "$$ROM"

guardar: validar-opciones
	@args=(); out=(); [[ "$$RECUPERADO" == 0 ]] || args+=(--recuperado); \
	  [[ -z "$$SALIDA" ]] || out+=("$$SALIDA"); \
	  $(PYTHON) pc/cartucho.py --puerto "$$PUERTO" "$${args[@]}" guardar --tamano "$$TAMANO" -- "$${out[@]}"

borrar: validar-opciones
	@args=(); [[ "$$RECUPERADO" == 0 ]] || args+=(--recuperado); \
	  $(PYTHON) pc/cartucho.py --puerto "$$PUERTO" "$${args[@]}" borrar
limpiar: borrar

restaurar: seguro
	$(PYTHON) micro/pc/fpga_config.py --puerto "$$PUERTO" restaurar
estado:
	$(PYTHON) micro/pc/fpga_config.py --puerto "$$PUERTO" estado

dependencias:
	$(PYTHON) -m pip install -r micro/pc/requirements.txt

clean:
	+$(MAKE) -C fpga clean
	+$(MAKE) -C micro clean
