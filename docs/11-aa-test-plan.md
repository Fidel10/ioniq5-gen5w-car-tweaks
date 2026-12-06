# 11 — Plano de teste AA wireless (SDP + WPP + AP)

**Estado:** preparado 2026-12-05, à espera do carro online.

## O que mudou no prior art (bRANC9 `dev`, 2026-12-03/04)

- `d202d82` publica o record SDP completo do AA: UUID + protocol list +
  **BluetoothProfileDescriptorList (Serial Port 0x1101 v1.2)** +
  **ServiceName "Android Auto"**. Motivo: o trace de 2026-12-02 mostrou que o
  telemóvel pedia A2DP/AVRCP/HFP/MAP e nunca o UUID do AA.
- `2cb3ec5` acrescenta `aa_wireless_probe.sh` (um ficheiro com o estado todo:
  mapas do shim, stats, AP, endpoint, sessiond, logs).
- `acf003e` mostra o chooser wireless no ecrã "ligue um cabo".
- O `aa_bootstrap` em `HEAD` está a meio de um refactor e **não compila**
  (`aa_vbtd_startup`/`AA_AP_DEFAULT_ADDRESS` sem definição). Para esta ronda
  usámos o shim de `29048f6` com o `register_sdp` de `d202d82` backportado.

## Artefactos

Bundle local: `/root/aa-test-bundle/`

| Ficheiro | sha256 |
|---|---|
| `bt/libaa_bootstrap.so` (47208 B, max GLIBC 2.14) | `a8bc0c94…` |
| `bin/aa_wireless_probe.sh` | `415514fd…` |

O shim precisa de `GLIBC_2.25` no máximo; foi ligado contra
`/root/hkg_SCOURGE/work/rootfs/lib/libc-2.25.so` e `libdl-2.25.so`
(`LC_ALL=C` é obrigatório no `build_target.py`, senão o `readelf` em pt-PT
falha a verificação).

## Sequência

1. Carro em cliente IOT; `mode=client`; AP desligado.
2. `upload-to-car.sh` — copia e verifica os sha256.
3. `aa-arm-test.sh` — backup dos pareamentos, escreve o endpoint, **um**
   restart do `vbtd` com `LD_PRELOAD` só no processo (`systemd-run vbtd-aa`).
4. Verificar `shim=loaded`, record SDP, perfil Serial Port, ServiceName,
   `rfcomm: create channel 8 -> rc=0` (`ARM_OK`).
5. **Ligar AP** no ecrã; telemóvel liga-se a `IONIQ5-CarPlay` (10.10.0.x).
6. **Desligar AP**; `aa-disarm-test.sh`; `aa_wireless_probe.sh`.
7. Critério: `paired_devices=2`, `shim_maps=0`, log com WPP/`rfcomm: open`.

## Não fazer

- Não substituir o nosso `wifi_daemon` pelo do bRANC9: divergiu ~6.5k linhas
  (multi-rede, AP purpose, SSH bound) e o nosso já tem o fix do ConnMan/AP.
- Não usar `recover` como rollback do teste; o rollback é o `aa-disarm-test.sh`.
- Não deixar o `aa_endpoint.conf` no disco fora do AP.

## Limite desta ronda

O shim não traz `aa_sessiond` nem os certificados; o TLS em 5288 não vai
completar. O objetivo é provar que o telemóvel vê o carro como head unit AA
wireless e troca WPP. A projeção exige a ronda seguinte (sessiond + certs).

## Resultado do teste de 2026-12-05

O plano funcionou até ao WPP e revelou o verdadeiro gate:

- O `ListenSPP` do vendor (não o nosso shim) criou o record e o servidor RFCOMM
  no **canal 3**; o telemóvel viu o AA, ligou-se e o vendor respondeu **UA**.
- Com o tap no `vbtd` e o responder WPP, o telemóvel recebeu as credenciais,
  **entrou no AP** (`10.10.0.15/.22/.45`) e **arrancou o AA**.
- Falhou no **TCP/TLS 5288**: o `AppProjection` não arranca o `TcpServer`
  porque o `vbtd` trata o AA como não-wireless (`SupportWirelessAA` stub = 0)
  e o comando D-Bus do HMI não é invocável externamente.
- Detalhes, cadeia interna e próximos passos: `docs/12-aa-wireless-findings.md`.
