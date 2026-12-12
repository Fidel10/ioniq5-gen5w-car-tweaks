# 18 — Acesso remoto ao carro (AP mode + GL.iNet + Tailscale)

Objetivo: trabalhar no head unit mesmo quando o carro está em **AP mode**
(`IONIQ5-CarPlay`, `10.10.0.1`), sem depender de estar em casa.

## Porque Tailscale no carro não basta

Em AP mode o `wlan0` é o AP; o carro **não tem uplink** para a internet. O
Tailscale no carro não consegue ligar. Em client/IOT funciona, mas isso é o
que já temos em casa. Para acesso remoto com AP ligado é preciso um segundo
caminho com internet — um router no carro.

O telemóvel em AP/IOT também só ajuda enquanto estiver no carro; quando sair,
o uplink desaparece.

## Arquitetura recomendada (GL.iNet)

```
telefone hotspot / LTE  ──WAN──►  GL.iNet  ──STA/Wi-Fi──►  AP do carro
                                   │                       10.10.0.1:2222
                                   └── Tailscale subnet router 10.10.0.0/24
laptop remoto ── Tailscale ──► GL.iNet ──► carro
```

- O GL.iNet fica no carro, alimentado por USB-C (5 V/3 A; usar um adaptador
  12 V→USB-C PD).
- WAN: hotspot do telemóvel por Wi-Fi/USB tethering ou um modem LTE USB.
- STA/LAN: liga-se ao AP do carro (`IONIQ5-CarPlay`, PSK) e recebe
  `10.10.0.x`.
- Tailscale no GL.iNet anuncia `10.10.0.0/24` como subnet route; o carro
  continua em AP, sem software novo.
- Do laptop: `ssh car@10.10.0.1 -p 2222` via tailnet.

## Modelos

- **GL-MT3000 (Beryl AX)** — Wi-Fi 6, USB-C, compacto; suficiente.
- **GL-AXT1800 (Slate AX)** — mais rápido, maior; se quiseres mais margem.
- Confirmar que o firmware tem a app **Tailscale** (GL.iNet 4.x) e suporta
  **subnet routing** e **repeater/USB tethering** em simultâneo.

## Configuração

1. Atualizar firmware; definir password de admin forte.
2. Ligar o WAN ao hotspot do telemóvel (ou LTE USB).
3. Ligar o GL.iNet como **cliente** ao AP do carro (`IONIQ5-CarPlay`) e
   confirmar `ping 10.10.0.1`.
4. Instalar Tailscale (Applications → Tailscale), autenticar com uma
   **auth key com tag `tag:car`**.
5. `tailscale up --advertise-routes=10.10.0.0/24 --accept-routes` (sem exit
   node; sem `--shields-up` para SSH).
6. Aprovar a subnet route no admin Tailscale; ACL só para a tua conta.
7. Testar do exterior: `ssh car@10.10.0.1 -p 2222`.

## Segurança

- Tailscale só na tailnet; ACL/tag; desativar admin WAN e SSH público no
  router.
- O dropbear do carro está em `0.0.0.0:2222` com password `electric`; para
  exposição remota, mudar para **key-only** e/ou restringir a firewall ao
  GL.iNet.
- PIN/toggle no router para ligar/desligar o Tailscale; não deixar o router
  com admin aberto.
- O router não altera o carro; remover é só desligá-lo.

## Alternativa sem hardware

AP+STA no BCM4359 (AP do carro + STA para IOT/hotspot) e Tailscale no carro.
Testar `iw list`/`wl apsta 1` quando o carro voltar; se o driver permitir, é a
solução mais compacta. Caso contrário, GL.iNet.
