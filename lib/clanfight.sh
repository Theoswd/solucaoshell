#
#/clanfight/dodge/?r=0
#/clanfight/attack/?r=0
#/clanfight/attackrandom/?r=0
#/clanfight/heal/?r=0
#/clanfight/stone/?r=0
#/clanfight/grass/?r=0
#/clanfight/?out_gate
clanfight_fight() {
  cd "$TMP" || return 1
  LA=4
  HPER=48
  RPER=15
  cf_access() {
    # Alvo cinza uma vez por pagina.
    if alvo_grey "$TMP/SRC"; then _grey=1; else _grey=0; fi
    grep -o -E '(/[a-z]+/[a-z]{0,4}at[a-z]{0,3}k/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n '1p' > ATK 2>/dev/null
    grep -o -E '(/[a-z]+/at[a-z]{0,3}k[a-z]{3,6}/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > ATKRND 2>/dev/null
    grep -o -E '(/clanfight/dodge/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > DODGE 2>/dev/null
    grep -o -E '(/clanfight/heal/[^A-Za-z0-9]r[^A-Za-z0-9][0-9]+)' "$TMP/SRC" | sed -n 1p > HEAL 2>/dev/null
    erva_gratis clanfight "$TMP/SRC" > GRASS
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
      luta_acao; printf "Em batalha clanfight - HP: %s%s\n" "$_hp" "$LUTA_ACAO"
      # Morto com a luta ainda na tela (ver luta_hp, em info.sh).
      if luta_hp "$_hp"; then
        # Antes de encerrar, tenta voltar: com unrip na pagina, ressuscitar()
        # rele a luta e a conta continua.
        if ressuscitar clanfight "$TMP/SRC"; then
          cf_access
          return
        fi
        LUTA_MOTIVO="o jogo declarou o personagem morto (HP 0 com a luta na tela)"
        batalha_limpar; echo 1 > BREAK_LOOP
        printf "Battle is over! (%s)\n" "$LUTA_MOTIVO"
      fi
    else
      # RECONFIRMA antes de desistir: uma leitura sem /dodge/ pode ser
      # transicao, rede ou link vazio que baixou a home. Rele UMA vez.
      if [ "${_reconf:-0}" = 0 ]; then
        _reconf=1
        (
          run_curl_exec "${URL}/clanfight" > "$TMP/SRC"
        ) </dev/null > /dev/null 2>&1 &
        time_exit 17
        cf_access
        return
      fi
      _reconf=0
      # Nem a releitura trouxe a esquiva: quem decide o fim e o jogo. A
      # releitura pode ter trazido o unrip.
      if ressuscitar clanfight "$TMP/SRC"; then
        cf_access
        return
      fi
      if luta_acabou "$TMP/SRC" clanfight; then
        echo 1 > BREAK_LOOP
        printf "Battle is over! (%s)\n" "$LUTA_MOTIVO"
      fi
    fi
  }

  # Limiar de cura uma vez por luta: depende so do HP maximo.
  awk -v ush="$(cat FULL)" -v hper="$HPER" 'BEGIN { printf "%.0f", ush * hper / 100 }' > HLHP
  _hlhp=`cat HLHP`; _old_hp=""
  _full_hp=""; { read -r _full_hp < FULL; } 2>/dev/null
  luta_inicio clanfight
  # Zerado ANTES da primeira leitura: uma luta ja encerrada (retomada) grava
  # o BREAK_LOOP nela.
  : > BREAK_LOOP
  cf_access
  cat HP > old_HP; _old_hp="$_hp"; _caiu=0
  # O laco de luta e um so para os eventos de cla (luta_laco, em info.sh).
  LL_PG="$TMP/SRC"; LL_RELE=/clanfight; LL_LER=cf_access; LL_BASE=HP; LL_CURA=erva; LL_ESQ=devida
  LL_ERVA=clanfight; LL_PAUSA=0.3s
  luta_laco

  unset cf_access _random
  func_unset
  printf "ClanFight ok\n"
  [ -t 1 ] && clear
}

clanfight_start() {
  # Chave FUNC_clan_fight (corrigida do antigo "figth"). Desligado depois do
  # evento_dedicar: cancela, senao a conta ficaria parada no evento_espera.
  [ "${FUNC_clan_fight:-y}" = "y" ] || { evento_cancelar clanfight; return 0; }
  cd "$TMP" || return 1
  case `date +%H:%M` in
  10:5[5-9]|18:5[5-9])
    full_atualizar "$TMP/FULL"
    (
      run_curl_exec "$URL/clanfight/?close=reward" > "$TMP/SRC"
    ) </dev/null > /dev/null 2>&1 &
    time_exit 17
    # Inscricao: a batalha fica anotada para o worker relancado voltar a ela.
    batalha_marcar clanfight
    evento_inscrever clanfight enterFight
    printf "The clan tournament will be started...\n"
    # Espera ate :59:30, so dentro da janela (espera_janela), escalonado por
    # conta em :59:00-:59:29 (janela_alvo).
    espera_janela 5500 `janela_alvo 5900`
    evento_inscrever clanfight enterFight
    link_acao "$TMP/SRC" clanfight > "$TMP/ACCESS" 2>/dev/null
    printf " Entering...\n"
    printf " Waiting...\n"
    # 95s: com a inscricao escalonada a conta pode entrar em :59:00.
    BREAK=$(($(date +%s) + 95))
    # Termina com LUTA na pagina (qualquer acao), nao so com a esquiva.
    until [ "`estado_luta "$TMP/SRC" clanfight`" = luta ] || [ "$(date +%s)" -gt "$BREAK" ]; do
      printf " ...\n%s\n" "`cat "$TMP/ACCESS"`"
      (
        run_curl_exec "${URL}/clanfight/" > "$TMP/SRC"
      ) </dev/null > /dev/null 2>&1 &
      time_exit 17
      link_acao "$TMP/SRC" clanfight > "$TMP/ACCESS" 2>/dev/null
      sleep 3
    done
    clanfight_fight
    ;;
  esac
}
