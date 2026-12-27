---
branch: feat/sac-1688-waits-notebook
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: 33f3553bcaa866dd3457dd646ffc1ad289b1b1502bdcb3ee25b30977a2cca84c
reviewed_code_sha256: 3d38869a5d7812279acaa064deef8839d854687c6149485624c12cec24c5224e
reviewed_head: 553c201ce6325f16f81cd934727a9470a131dae0
findings_total: 10
findings_real: 10
findings_blocking: 2
tokens: 0
duration_min: 9
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, que reprovou a 1ª versão e releu e aprovou as curas"
nota: "tokens: 0 = não medido. Rede, SSH, systemd e o recebedor instalado não entraram nas medidas; o atraso na tela se mede depois de instalar."
---

# Passada adversarial: `feat/sac-1688-waits-notebook`

## O que muda

O notebook manda à VPS, num recado à parte, se cada sessão dos repos liberados espera o maestro (sim ou não) e o número de
perguntas abertas. A mesa do operador mostra isso no posto certo. O PR deixa de ter linha por máquina, e o GitHub é
perguntado a cada 30 s. Sessão morta deixa de contar como espera.

## Achados

1. **Bloqueante, curado:** uma sessão no estado `shell` derrubava a cena inteira do operador. O estado passou a ser aceito
   numa lista e faltava na outra; agora a bancada cobra as duas iguais.
2. **Bloqueante, curado:** um menu aberto pela própria pessoa no notebook acendia o posto na VPS. A mesa e o recado usam
   agora a mesma régua, e só a espera certa viaja como sim.
3. Estado de fundo desconhecido saía como «não espera»: agora a leitura inteira é não medida. Curado.
4. Rodada interrompida deixava o pulso órfão com a trava. Curado e medido com INT, TERM e HUP.
5. A doc prometia o número de perguntas em segundos. Texto corrigido.
6. As pastas de config declaradas não entravam no recado. Curado.
7. Nome de máquina inválido lia a pasta corrente. Curado.

A releitura comparou a régua da mesa local antes e depois em 1890 combinações: saída idêntica.

## Mutantes

Um por bloqueante, mortos: o estado que falta em `LIVE_NOTES` e a dúvida que viaja como espera.

## Limites declarados

- A dúvida viaja como «não espera», porque o recado só tem sim ou não.
- Pasta de config declarada que não existe deixa o recado das sessões sem medida, até sair da lista.
- A mesma sessão em duas pastas pode contar duas vezes numa medida; a seguinte corrige.
- A rodada morta por KILL deixa o pulso acabar sozinho e dois arquivos temporários.
- Pergunta aberta sem mudança de estado da sessão leva até 10 min.
