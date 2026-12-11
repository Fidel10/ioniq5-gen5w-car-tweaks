# 17 — TBT no HUD/cluster (Android Auto)

> Nota: “HDA” aqui é interpretado como **HUD** (head-up display) / cluster.
> Se querias dizer Highway Driving Assist, é outro assunto.

## O que já se sabe

O HUD e o cluster do IONIQ 5 (3D-High / `canDBGen >= 2`) são alimentados
pelos mesmos frames de navegação que o AppNavi envia ao MICOM. O
LocalPaperAI (`iap2-bridge/src/hud.rs`) já escreve esses frames em
**`/dev/ttyS1`** e validou o HUD num IONIQ 6 `260128` com CarPlay:

| Conteúdo | ID 3D-High | Formato (resumo) |
|---|---|---|
| Manobra / distância / modo | `0x4CC` | `[mode, 00, 00, arrow, metres LE, 00, 00]` (far/near) |
| Barra de aproximação | `0x640` | `[metres LE, 00, 00, FF, FF, FF, bar]` |
| Destino / ETA | `0x4E8` | `[tenths<<4|unit, ETA h, ETA m, arrow, distance LE, 60, 00]` |
| Texto (rua/destino) | TP `0x6E7` | MICOM ISO-TP `AA 04 03 ...`; `F0` rua, `F4 00` destino |

No Inster/2D os equivalentes são `0x115`, `0x123`, `0x1E7`, TP `0x49B`
(distâncias big-endian). O NDG confirma a tradução 2D→3D-High em
`features/can-tx/3D-HIGH-TX.md`; a parte 3D-High é **teoria** no NDG, mas o
LocalPaperAI validou o HUD com estes IDs no IONIQ 6.

## Caminho AA → HUD

O AA não entrega TBT como frames CAN. O NDG resolve com:

1. **`aa_nav.so`** injetado no `AppProjection` (ptrace, RAM-only) que
   intercepta o `NavigationStatusEndpoint` (GOT `0x29eb38`, criado em
   `CAndroidAutoMain::initOptionalServices` `0x4b1b0`) e faz o parse dos
   protobufs de navegação (`0x8003..0x8007`).
2. Um **follower** que traduz a manobra/distância/ETA para os frames do
   cluster/HUD e os envia ao MICOM (`SetCANMicomRecv`/CANService) ou escreve
   diretamente no `/dev/ttyS1` como o `hud.rs`.
3. Um “own” flag/shim para o nav OEM não sobrescrever os nossos frames
   enquanto o AA guia; o `hud.rs` reenvia `0x4CC`/`0x4E8` a cada 200 ms.

O código do parser AA (`aa_nav_shim.c`, `aa_nav_parse.h`) e o follower
(`tooling/modules/aa-cluster-tbt`, `tooling/modules/can-tx`) são públicos no
NDG (GPL-3.0-or-later). O `hud.rs` é AGPL no LocalPaperAI. Podemos adaptar
com atribuição, mas não copiar sem verificar compatibilidade AGPL/GPL.

## Plano de teste (quando o carro voltar)

1. **Demo HUD parked**: confirmar `/dev/ttyS1`, permissões/SMACK e escrever
   um conjunto estático `0x4CC`/`0x640`/`0x4E8` (ex.: “direita 250 m”) com
   clear no fim. É reversível e não precisa de AA.
2. **Sniff OEM**: com o nav OEM a guiar, confirmar os IDs/bytes 3D-High no
   MICOM (o UART não aparece no can1); comparar com `hud.rs`.
3. **Extração AA**: compilar/injetar o parser do NDG no `AppProjection` e
   confirmar os campos (manobra, distância, ETA) num session AA parado.
   Atenção: o nosso perfil tem a `liblinux` patchada; testar a coexistência,
   ou fazer a injeção numa sessão só para TBT.
4. **Follower**: traduzir para 3D-High e escrever no `/dev/ttyS1`; clear em
   stop/disconnect; manter o nav OEM suprimido enquanto guia.
5. **Drive test** em estrada conhecida; validar setas, barra, rua, destino,
   ETA; reverter tudo no fim.

## Riscos

- 3D-High é teoria no NDG; o HUD do IONIQ 5 pode ter diferenças em relação ao
  IONIQ 6 do LocalPaperAI.
- Escrever no `/dev/ttyS1`/MICOM pode afetar cluster/HUD; usar clear frames e
  um botão de pânico.
- Coexistência com a `liblinux` patchada do rastalr não está testada; o NDG
  avisa para não misturar com o injetor do receiver.
- Não há 360 camera no nosso carro; o risco de câmara preta não se aplica.
