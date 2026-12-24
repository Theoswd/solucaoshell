clancoliseum_fight() {
  src_ram="$TMP/ccol_src"
  full_ram="$TMP/ccol_full"
  cd "$TMP" || return 1

  LA=4
  HPER=48
  RPER=15

  cf_access() {
    # Alvo cinza uma vez por pagina.
    if alvo_grey "$src_ram"; then _grey=1; else _grey=0; fi
    grep -o -E '(/clancoliseum/[a-z]{0,4}at[a-z]{0,3}k/[?]r[=][0-9]+)' "$src_ram" | sed -n '1p' > ATK 2>/dev/null
    grep -o -E '(/clancoliseum/at[a-z]{0,3}k[a-z]{3,6}/[?]r[=][0-9]+)' "$src_ram" | sed -n 1p > ATKRND 2>/dev/null
    grep -o -E '(/clancoliseum/dodge/[?]r[=][0-9]+)' "$src_ram" | sed -n 1p > DODGE 2>/dev/null
    grep -o -E '(/clancoliseum/heal/[?]r[=][0-9]+)' "$src_ram" | sed -n 1p > HEAL 2>/dev/null
    alvo_nome "$src_ram" > USER 2>/dev/null
    aliado_ler cla
    grep -o -E "(hp)[^A-Za-z0-9]{1,4}[0-9][0-9']{0,12}" "$src_ram" | sed "s,hp[']\\/[>],,;s,\ ,,;s,',,g" > USH 2>/dev/null
    # HP da pagina lido uma vez; cura e esquiva comparadas uma vez por pagina.
    _hp=`cat USH`
    _cura=0; [ -s HEAL ] && awk -v ush="$_hp" -v hlhp="$_hlhp" 'BEGIN { exit !(ush < hlhp) }' && _cura=1
    # Vida das ultimas leituras (dano dos ultimos 15s, para a esquiva: ver
    # esquiva_devida, em info.sh). So read e aritmetica.
    dano_registrar "$_hp"

    if grep -q -o '/dodge/' "$src_ram"; then
      # A pagina respondeu com a luta: sessao confirmada.
      _reconf=0
      sessao_marcar
      luta_acao; printf "Em batalha clancoliseum - HP: %s%s\n" "$_hp" "$LUTA_ACAO"
      # Morto com a luta ainda na tela (ver luta_hp, em info.sh).
      if luta_hp "$_hp"; then
        # Antes de encerrar, tenta voltar: com unrip na pagina, ressuscitar()
        # rele a luta e a conta continua.
        if ressuscitar clancoliseum "$src_ram"; then
          cf_access
          return
        fi
        LUTA_MOTIVO="o jogo declarou o personagem morto (HP 0 com a luta na tela)"
        batalha_limpar; echo 1 > BREAK_LOOP
        printf "Battle over! (%s)\n" "$LUTA_MOTIVO"
      fi
    else
      # RECONFIRMA antes de desistir (transicao/soluco de rede/link vazio->home):
      # rele a pagina de luta UMA vez e reavalia; so encerra se nao houver /dodge/.
      if [ "${_reconf:-0}" = 0 ]; then
        _reconf=1
        (
          run_curl_exec "${URL}/clancoliseum" > "$src_ram"
        ) </dev/null > /dev/null 2>&1 &
        time_exit 17
        cf_access
        return
      fi
      _reconf=0
      # Nem a releitura trouxe a esquiva: quem decide o fim e o jogo. A
      # releitura pode ter trazido o unrip.
      if ressuscitar clancoliseum "$src_ram"; then
        cf_access
        return
      fi
      if luta_acabou "$src_ram" clancoliseum; then
        echo 1 > BREAK_LOOP
        printf "Battle over! (%s)\n" "$LUTA_MOTIVO"
      fi
    fi
  }

  # Limiar de cura uma vez por luta: depende so do HP maximo.
  awk -v ush="$(cat "$full_ram")" -v hper="$HPER" 'BEGIN { printf "%.0f", ush * hper / 100 }' > HLHP
  _hlhp=`cat HLHP`; _old_hp=""
  _full_hp=""; { read -r _full_hp < "$full_ram"; } 2>/dev/null
  luta_inicio clancoliseum
  # Zerado ANTES da primeira leitura: uma luta ja encerrada (retomada) grava
  # o BREAK_LOOP nela.
  : > BREAK_LOOP
  cf_access
  cat USH > old_HP; _old_hp="$_hp"; _caiu=0
  # O laco de luta e um so para os eventos de cla (luta_laco, em info.sh).
  LL_PG="$src_ram"; LL_RELE=/clancoliseum; LL_LER=cf_access; LL_BASE=USH; LL_CURA=elixir; LL_ESQ=devida
  luta_laco

  rm -f "$src_ram" "$full_ram"
  unset src_ram full_ram ACCESS cf_access
  printf "Clancoliseum ok\n"
  [ -t 1 ] && clear
}

clancoliseum_start() {
  src_ram="$TMP/ccol_src"
  full_ram="$TMP/ccol_full"

  case `date +%H:%M` in
  10:2[5-9]|14:5[5-9])
    # Disponibilidade pelo jogo, nao pelo calendario: o Coliseu do Cla tem
    # temporadas, e fora delas a pagina nao oferece inscricao. So se inscreve
    # se houver enterFight (ou dodge, luta ja em andamento); nenhuma data e
    # consultada.
    (
      run_curl_exec "$URL/clancoliseum/?close=reward" > "$src_ram"
    ) </dev/null > /dev/null 2>&1 &
    time_exit 17

    if ! grep -q -E '/clancoliseum/(enterFight|dodge)' "$src_ram"; then
      printf "Clan coliseum: sem inscricao disponivel agora - pulando\n"
      # Sem inscricao: apaga a dedicacao para a conta voltar ja para a rotina.
      evento_cancelar clancoliseum 2>/dev/null
      rm -f "$src_ram" "$full_ram"
      unset src_ram full_ram
      return 0
    fi

    full_atualizar "$full_ram"
    # Inscricao: a batalha fica anotada para o worker relancado voltar a ela.
    batalha_marcar clancoliseum
    evento_inscrever clancoliseum enterFight "$src_ram"
    printf "Clan coliseum will be started...\n"

    # Ate :x9:50-:x9:59, escalonado por conta (janela_alvo, em info.sh).
    case `date +%H:%M` in
    10:2[5-9]) espera_janela 2500 `janela_alvo 2950 10` ;;
    14:5[5-9]) espera_janela 5500 `janela_alvo 5950 10` ;;
    esac

    (
      run_curl_exec "$URL/clancoliseum/" > "$src_ram"
    ) </dev/null > /dev/null 2>&1 &
    time_exit 17
    ACCESS=`link_acao "$src_ram" clancoliseum`
    printf " Entering...\n"
    printf " Waiting...\n"

    # Espera pelo inicio: 60s, ate QUALQUER acao do evento (cada conta entra
    # num segundo diferente). O ACCESS mantem o caminho do evento (link_acao).
    BREAK=$(($(date +%s) + 60))

    until [ "`estado_luta "$src_ram" clancoliseum`" = luta ] || [ "$(date +%s)" -gt "$BREAK" ]; do
      printf " ...\n%s\n" "$ACCESS"
      (
        run_curl_exec "${URL}/clancoliseum/" > "$src_ram"
      ) </dev/null > /dev/null 2>&1 &
      time_exit 17
      ACCESS=`link_acao "$src_ram" clancoliseum`
      sleep 3
    done

    if [ -n "$ACCESS" ]; then
      clancoliseum_fight
    else
      # Nada do coliseu do cla na pagina: nao ha luta a retomar depois.
      batalha_limpar
      rm -f "$src_ram" "$full_ram"
      unset src_ram full_ram ACCESS
    fi
    ;;
  esac
}
