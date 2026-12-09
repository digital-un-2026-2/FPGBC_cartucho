# Construcción e instalación del firmware CH32V203.
.DEFAULT_GOAL := compilar
.NOTPARALLEL:
PERFIL ?= cartucho
export PERFIL
.PHONY: all compilar instalar clean
all: compilar

# Se recompila siempre: las dependencias TinyUSB están fuera del repositorio.
compilar:
	bash build.sh "$$PERFIL"

# BOOT0 debe estar activo; cargar.sh comprueba que el bootloader esté presente.
instalar: compilar
	bash cargar.sh "$$PERFIL"

clean:
	rm -rf -- build
