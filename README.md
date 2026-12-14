# Gravar Reunião

**Um botão, e a reunião inteira fica gravada: a tela, a sua voz e a voz de quem está do outro lado.**
Sem app pago, sem bot entrando na chamada, sem mandar o áudio pra nuvem de ninguém. Sai um `.mp4` pra rever
e um `.m4a` pronto pra transcrever e virar ata.

Nasceu de um problema simples: eu queria o que os apps de "meeting notes" fazem (Granola, Otter e cia., na faixa
de US$ 10 a 20 por mês) e o botão de gravar do Google Meet só existe no plano pago do Workspace. Os gravadores de
tela comuns pegam o microfone **ou** o som do PC, quase nunca os dois bem mixados. Então montei o meu.

![fluxo](https://img.shields.io/badge/gravar-→%20transcrever%20→%20ata-c01c28)

## O que ele faz

- **Grava a tela escolhida + microfone + tudo que sai pelo som do PC**, mixados numa trilha só, com limitador
  pra voz perto do microfone não estourar.
- **Pega o som de todas as saídas de uma vez** (caixa do notebook, fone Bluetooth, HDMI). Se você trocar de fone
  no meio da chamada, a voz dos outros continua sendo gravada.
- **Funciona com monitor ligado por adaptador USB** (DisplayLink e afins), que a maioria dos gravadores no Linux
  simplesmente não enxerga. Detalhes abaixo.
- **App e terminal usam o mesmo motor**: dá pra começar pelo app e parar pelo terminal, por atalho de teclado ou
  pelo indicador da barra. Fechar a janela não para a gravação; reabrindo, o cronômetro continua de onde estava.
- **Grava só áudio** quando a tela não importa (`--so-audio`).

```
$ gravar-reuniao start
🔴 Gravando: ~/Videos/Gravações/reunioes/reuniao-20261214-150210 (tela eDP-1 + mic + 2 saída(s) de som)
$ gravar-reuniao stop
⏳ Juntando o áudio…
⏹️  Finalizado: ~/Videos/Gravações/reunioes/reuniao-20261214-150210.mp4
Duração: 47min12s
```

## Como funciona por dentro

```
                 ┌─ tela ligada na placa (KMS) ou portal ─────────────────────────────┐
 start ──────────┤  gpu-screen-recorder: vídeo + trilha 1 (mic) + trilha 2 (saídas)    ├──┐
                 └────────────────────────────────────────────────────────────────────┘  │
                 ┌─ monitor por adaptador USB (DisplayLink/evdi) ─────────────────────┐  │  stop:
                 │  wf-recorder (vídeo, VAAPI)  +  ffmpeg (mic + saídas, amix)        ├──┼─ amix + alimiter,
                 └────────────────────────────────────────────────────────────────────┘  │  vídeo copiado
                                                                                          ▼
                                                              reuniao-AAAAMMDD-HHMMSS.mp4 + .m4a
```

- **Duas vias, escolhidas sozinhas.** Se a tela aparece pro `gpu-screen-recorder` (KMS ou portal), ele grava tudo
  num processo só, com o mic e as saídas em trilhas separadas; no `stop` o ffmpeg mistura as trilhas e **copia o
  vídeo sem recodificar**. Se não aparece, vai pelo `wf-recorder` (vídeo) + `ffmpeg` (áudio) em paralelo.
- **Som dos outros = monitor das saídas.** No PipeWire/PulseAudio cada saída de som tem um "monitor". O motor
  lista todas as saídas reais e grava o monitor de cada uma junto com o microfone padrão.
- **A pasta segue o sistema** (`XDG_VIDEOS_DIR`), e tudo é configurável por variável ou por
  `~/.config/gravar-reuniao/config` (veja `config.exemplo`).

## Problemas que deram trabalho (e como ficaram resolvidos)

**Monitor por USB não grava.** O `gpu-screen-recorder` captura pelo KMS, e um monitor ligado por adaptador
DisplayLink (driver `evdi`) não existe pro KMS. Pelo portal, o compositor entrega a imagem desse monitor em memória
comum (shm), e o gsr recusa ("failed to provide dmabuf"). Solução: detectar se a tela está na lista do gsr e, se não
estiver, gravar o vídeo com o `wf-recorder` e o áudio com o `ffmpeg`, separados.

**Áudio adiantado em relação à imagem.** Com dois processos, o `wf-recorder` leva de 0,2 a 1,1 s pra entregar o
primeiro quadro, enquanto o áudio já está gravando. Como os dois **param juntos**, o motor alinha pelo **fim**: mede
as duas durações e corta do começo do áudio a diferença. A conta fica no log
(`alinhamento: vídeo 2831.4s, áudio 2832.3s → corta 0.900s do começo do áudio`).

**VAAPI que quebrava no `hwupload`.** O `wf-recorder` precisa do render node **real** (`/dev/dri/renderD129`).
Passando o link de `/dev/dri/by-path/...`, ele não reconhece a placa, desliga o DMA-BUF e quebra. Em notebook
híbrido, o motor ainda escolhe a GPU integrada (Intel, depois AMD), porque a NVIDIA costuma estar dormindo.

**O `stop` matava o processo errado.** Com `setsid ffmpeg &`, o setsid forka de novo e o `$!` guardado deixa de ser
o PID do ffmpeg: a gravação ficava órfã, rodando pra sempre. Trocado por `nohup`, que mantém o PID.

**ffmpeg travado no meio do nada.** Com o nome do arquivo só até o minuto, duas gravações no mesmo minuto
colidiam e o ffmpeg ficava parado esperando alguém responder "Overwrite? [y/N]". Agora o nome tem segundos e todo
ffmpeg roda com `-nostdin -n`.

**Áudio em dobro.** Quem usa efeitos de áudio (EasyEffects e afins) tem um sink virtual que repete o som. Gravar o
monitor dele e o da saída real duplicava tudo. Ele fica numa lista de ignorados (`GRAVAR_PULAR_SINKS`).

**Janela transparente.** Com GTK4 puro, alguns temas deixavam a janela sem fundo. Com `Adw.Application`
(libadwaita) ela segue o tema direito. Em compositor sem barra de título, o fundo inteiro é alça pra arrastar.

**"0 KiB" no log.** Não é defeito: o muxer grava em blocos de 256 KB e o arquivo cresce aos saltos. O que indica
que está gravando é o `time=` andando.

## Instalação

Dependências: `ffmpeg`, `pipewire-pulse` (ou PulseAudio), `jq`, `libnotify`, `python-gobject` + `libadwaita`,
`gpu-screen-recorder`. Opcional: `wf-recorder` (monitores por USB, em compositor wlroots como Hyprland e Sway).

```bash
git clone https://github.com/Dozsantoz/gravar-reuniao
cd gravar-reuniao
./instalar.sh            # copia pra ~/.local/bin e cria o atalho "Gravar Reunião" no menu
./instalar.sh --desfazer # remove (as gravações ficam)
```

- **Hyprland:** o app lista os monitores e lembra a última tela escolhida. Atalho de teclado sugerido:
  `bind = SUPER SHIFT, R, exec, gravar-reuniao toggle` (grava a tela com o foco e avisa por notificação).
- **GNOME / KDE (Wayland):** a gravação vai pelo portal do sistema, que abre o seletor de tela na hora de começar. (Meu uso diário é no Hyprland; esse caminho segue o que o gpu-screen-recorder oferece e ainda não testei numa sessão GNOME/KDE.)
- Conferir o que ele vai usar: `gravar-reuniao config` (pasta, GPU, microfone e saídas de som).

## Da gravação à ata

O `.m4a` sai pronto pra transcrição local, sem mandar o áudio pra nenhum serviço:

```bash
# whisper.cpp
ffmpeg -i reuniao-20261214-150210.m4a -ar 16000 -ac 1 reuniao.wav
whisper-cli -m ggml-large-v3-turbo.bin -l pt -otxt -osrt -f reuniao.wav

# ou faster-whisper (GPU)
python -c "from faster_whisper import WhisperModel as W; m=W('large-v3'); \
[print(f'[{s.start:7.1f}] {s.text}') for s in m.transcribe('reuniao-20261214-150210.m4a', language='pt')[0]]"
```

Com a transcrição na mão, qualquer LLM monta a ata: decisões, pendências com dono e prazo, e o que ficou em aberto.
Avise os participantes de que a reunião está sendo gravada.

## Testes

```bash
./testes/teste-finalizar.sh
```

Gera brutos sintéticos com o próprio ffmpeg (nenhuma gravação de verdade) e confere os dois caminhos: as 2 trilhas
do gpu-screen-recorder virando 1, e o alinhamento pelo fim no caminho wf-recorder (áudio 1 s mais comprido → corta 1 s).

## Comandos

| Comando | O que faz |
|---|---|
| `gravar-reuniao start [--tela NOME] [--so-audio]` | começa (sem `--tela`, grava a tela com o foco) |
| `gravar-reuniao stop` | para, junta o áudio e mostra o arquivo e a duração |
| `gravar-reuniao toggle` | liga/desliga, com notificação (pra atalho de teclado) |
| `gravar-reuniao status` | gravando ou não, e o tamanho até agora |
| `gravar-reuniao telas` | telas disponíveis (usado pelo app) |
| `gravar-reuniao config` | mostra a configuração efetiva |

Licença MIT.
