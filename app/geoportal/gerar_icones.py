"""Gera os ícones PNG do app (192 e 512 px) sem dependências: roda na construção da imagem Docker."""
import math
import pathlib
import struct
import zlib

FUNDO, VERDE = (10, 38, 22), (92, 207, 105)
FOLHA = [(12.5, 25.5), (16, 16), (26.5, 12.5), (23, 22)]   # coordenadas no quadro 38x38 do icone.svg


def dentro(px, py, poli):
    d = False
    j = len(poli) - 1
    for i in range(len(poli)):
        xi, yi = poli[i]; xj, yj = poli[j]
        if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
            d = not d
        j = i
    return d


def mistura(a, b, t):
    return tuple(round(a[k] * (1 - t) + b[k] * t) for k in range(3))


def gerar(n: int) -> bytes:
    s = 38 / n
    linhas = []
    for y in range(n):
        linha = bytearray([0])
        for x in range(n):
            u, v = (x + .5) * s, (y + .5) * s
            r = math.hypot(u - 19, v - 19)
            cor = FUNDO
            if abs(r - 14.5) < .7:
                cor = mistura(FUNDO, VERDE, .55)
            elif abs(r - 9.5) < .55:
                cor = mistura(FUNDO, VERDE, .35)
            if dentro(u, v, FOLHA):
                # nervura da folha
                cor = FUNDO if abs((v - 25.5) + (u - 12.5)) < .7 and u < 21 else VERDE
            linha += bytes(cor)
        linhas.append(bytes(linha))
    def bloco(tipo, dados):
        return struct.pack(">I", len(dados)) + tipo + dados + struct.pack(">I", zlib.crc32(tipo + dados) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + bloco(b"IHDR", struct.pack(">IIBBBBB", n, n, 8, 2, 0, 0, 0))
            + bloco(b"IDAT", zlib.compress(b"".join(linhas), 9)) + bloco(b"IEND", b""))


if __name__ == "__main__":
    pasta = pathlib.Path(__file__).resolve().parent / "static"
    for n in (192, 512):
        (pasta / f"icone-{n}.png").write_bytes(gerar(n))
    print("Ícones gerados.")
