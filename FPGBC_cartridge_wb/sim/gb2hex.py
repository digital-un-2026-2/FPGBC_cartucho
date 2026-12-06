#!/usr/bin/env python3
"""Convierte una imagen .gb a texto para $readmemh: un byte por línea.

Con un tercer argumento opcional se toman solo los primeros N bytes.
"""
import sys


def main() -> None:
    if len(sys.argv) not in (3, 4):
        sys.exit("uso: gb2hex.py imagen.gb salida.hex [n_bytes]")
    with open(sys.argv[1], "rb") as f:
        datos = f.read()
    if len(sys.argv) == 4:
        datos = datos[: int(sys.argv[3], 0)]
    with open(sys.argv[2], "w") as f:
        f.writelines(f"{b:02x}\n" for b in datos)


if __name__ == "__main__":
    main()
