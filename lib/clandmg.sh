#
#/clandmgfight/dodge/?r=0
#/clandmgfight/attack/?r=0
#/clandmgfight/attackrandom/?r=0
#/clandmgfight/heal/?r=0
#/clandmgfight/stone/?r=0
#/clandmgfight/grass/?r=0
#/clandmgfight/?out_gate
clandmgfight_fight() {
  cd "$TMP" || return 1
  LA=4
  HPER=48
  RPER=15
  cf_access() {
    # Alvo cinza uma vez por pagina.
    if alvo_grey "$TMP/SRC"; then _grey=1; else _grey=0; fi
    grep -o -E '(/[a-z]+/[a-z]{0,4}at[a-z]{0,3}k/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n '1p' > ATK 2>/dev/null
    grep -o -E '(/[a-z]+/at[a-z]{0,3}k[a-z]{3,6}/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > ATKRND 2>/dev/null
    grep -o -E '(/clandmgfight/dodge/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > DODGE 2>/dev/null
    grep -o -E '(/clandmgfight/heal/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > HEAL 2>/dev/null
    erva_gratis clandmgfight "$TMP/SRC" > GRASS
    alvo_nome "$TMP/SRC" > USER 2>/dev/null
    aliado_ler cla
    grep -o -E "(hp)[^A-Za-z0-9]{1,4}[0-9][0-9']{0,12}" "$TMP/SRC" | sed "s,hp[']\\/[>],,;s,\ ,,;s,',,g" > HP 2>/dev/null
    # HP da pagina lido uma vez; cura e esquiva comparadas uma vez por pagina.
    _hp=`cat HP`
    _cura=0; { [ -s HEAL ] || [ -s GRASS ]; } && awk -v ush="$_hp" -v hlhp="$_hlhp" 'BEGIN { exit !(ush < hlhp) }' && _cura=1
    # Vida das ultimas leituras (dano dos ultimos 15s, para a esquiva: ver
    # esquiva_devida, em info.sh). So read e aritmetica.
    dano_registrar "$_hp"
    if grep -q -o '/dodge/' "$TMP/SRC"; then
      # A pagina respondeu com a luta: sessao confirmada.
      _reconf=0
      sessao_marcar
      luta_acao; printf "Em batalha clandmg - HP: %s%s\n" "$_hp" "$LUTA_ACAO"
      # Morto com a luta ainda na tela (ver luta_hp, em info.sh).
      if luta_hp "$_hp"; then
        # Antes de encerrar, tenta voltar: com unrip na pagina, ressuscitar()
        # rele a luta e a conta continua.
        if ressuscitar clandmgfight "$TMP/SRC"; then
          cf_access
          return
        fi
        LUTA_MOTIVO="o jogo declarou o personagem morto (HP 0 com a luta na tela)"
        batalha_limpar; echo 1 > BREAK_LOOP
        printf "Battle is over! (%s)\n" "$LUTA_MOTIVO"
      fi
    else
      # RECONFIRMA antes de desistir (transicao/soluco de rede/link vazio->home):
      # rele a pagina de luta UMA vez e reavalia; so encerra se nao houver /dodge/.
      if [ "${_reconf:-0}" = 0 ]; then
        _reconf=1
        (
          run_curl_exec "${URL}/clandmgfight" > "$TMP/SRC"
        ) </dev/null > /dev/null 2>&1 &
        time_exit 17
        cf_access
        return
      fi
      _reconf=0
      # Nem a releitura trouxe a esquiva: quem decide o fim e o jogo. A
      # releitura pode ter trazido o unrip.
      if ressuscitar clandmgfight "$TMP/SRC"; then
        cf_access
        return
      fi
      if luta_acabou "$TMP/SRC" clandmgfight; then
        echo 1 > BREAK_LOOP
        printf "Battle is over! (%s)\n" "$LUTA_MOTIVO"
      fi
    fi
  }

  # Limiar de cura uma vez por luta: depende so do HP maximo.
  awk -v ush="$(cat FULL)" -v hper="$HPER" 'BEGIN { printf "%.0f", ush * hper / 100 }' > HLHP
  _hlhp=`cat HLHP`; _old_hp=""
  _full_hp=""; { read -r _full_hp < FULL; } 2>/dev/null
  luta_inicio clandmgfight
  # Zerado ANTES da primeira leitura: uma luta ja encerrada (retomada) grava
  # o BREAK_LOOP nela.
  : > BREAK_LOOP
  cf_access
  cat HP > old_HP; _old_hp="$_hp"; _caiu=0
  # O laco de luta e um so para os eventos de cla (luta_laco, em info.sh).
  LL_PG="$TMP/SRC"; LL_RELE=/clandmgfight; LL_LER=cf_access; LL_BASE=HP; LL_CURA=erva; LL_ESQ=devida
  LL_ERVA=clandmgfight; LL_PAUSA=0.3s
  luta_laco

  unset cf_access _random
  func_unset
  printf "Clan duel ok\n"
  [ -t 1 ] && clear
}

# Rodadas em laco, uma inscricao por rodada.
#
# LIMITES DAS RODADAS (a luta em si nao muda):
#   - so com cla: o duelo e de cla, como os outros eventos de cla (run.sh);
#   - nenhuma rodada nova a partir de :45: a rodada leva ate ~3 min e o Vale
#     inscreve as :55 (09:55 e 21:55);
#   - duas rodadas seguidas sem luta encerram: sem adversario, cada rodada
#     eram ~50 pedidos (espera e confirmacao do fim) e o laco seguia ate :49.
clandmgfight_start() {
  cd "$TMP" || return 1
  if [ -z "$CLD" ]; then
    printf "Clan duel: conta sem cla - pulando\n"
    return 1
  fi
  _dm_vazias=0
  while :; do
  # Rodada anterior sem luta na tela (luta_hp/luta_acabou nao viram luta).
  if [ "$_dm_vazias" -ge 2 ]; then
    printf "Clan duel: duas rodadas seguidas sem luta - encerrando\n"
    break
  fi
  case `date +%H:%M` in
  09:2[5-9]|21:2[5-9])
    full_atualizar "$TMP/FULL"
    (
      run_curl_exec "$URL/clandmgfight/?close=reward" > "$TMP/SRC"
    ) </dev/null > /dev/null 2>&1 &
    time_exit 17
    # Inscricao: a batalha fica anotada para o worker relancado voltar a ela.
    batalha_marcar clandmgfight
    evento_inscrever clandmgfight enterFight
    printf "The clan duel will be started...\n"
    # Espera ate :29:30, so dentro da janela (espera_janela); atrasada, segue
    # direto para a inscricao (o duelo aceita entrada durante :3x).
    espera_janela 2500 `janela_alvo 2900`
    evento_inscrever clandmgfight enterFight
    link_acao "$TMP/SRC" clandmgfight > "$TMP/ACCESS" 2>/dev/null
    printf " Entering...\n"
    printf " Waiting...\n"
    # 95s: a inscricao e escalonada por conta (janela_alvo).
    BREAK=$(($(date +%s) + 95))
    until [ "`estado_luta "$TMP/SRC" clandmgfight`" = luta ] || [ "$(date +%s)" -gt "$BREAK" ]; do
      printf " ...\n%s\n" "`cat "$TMP/ACCESS"`"
      (
        run_curl_exec "${URL}/clandmgfight/" > "$TMP/SRC"
      ) </dev/null > /dev/null 2>&1 &
      time_exit 17
      link_acao "$TMP/SRC" clandmgfight > "$TMP/ACCESS" 2>/dev/null
      sleep 3
    done
    clandmgfight_fight
    if [ "${_lt_lutou:-0}" = 1 ]; then _dm_vazias=0; else _dm_vazias=$(( _dm_vazias + 1 )); fi
    sleep 10s
    ;;
  09:3[0-9]|09:4[0-4]|21:3[0-9]|21:4[0-4])
    printf "The clan duel will be started...\n"
    batalha_marcar clandmgfight
    evento_inscrever clandmgfight enterFight
    link_acao "$TMP/SRC" clandmgfight > "$TMP/ACCESS" 2>/dev/null
    printf " Entering...\n"
    printf " Waiting...\n"
    BREAK=$(($(date +%s) + 60))
    until [ "`estado_luta "$TMP/SRC" clandmgfight`" = luta ] || [ "$(date +%s)" -gt "$BREAK" ]; do
      printf " ...\n%s\n" "`cat "$TMP/ACCESS"`"
      (
        run_curl_exec "${URL}/clandmgfight/" > "$TMP/SRC"
      ) </dev/null > /dev/null 2>&1 &
      time_exit 17
      link_acao "$TMP/SRC" clandmgfight > "$TMP/ACCESS" 2>/dev/null
      sleep 3
    done
    clandmgfight_fight
    if [ "${_lt_lutou:-0}" = 1 ]; then _dm_vazias=0; else _dm_vazias=$(( _dm_vazias + 1 )); fi
    sleep 10s
    ;;
  *) break ;;
  esac
  done
  unset _dm_vazias
}
