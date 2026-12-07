LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.numeric_std.all;

ENTITY controle_joystick IS
    PORT (
        clk_25m       : IN  STD_LOGIC;
        clk_10m       : IN  STD_LOGIC;
        rst_n         : IN  STD_LOGIC;
        -- Botões do Joystick Shield (ativos em '0'): D2=A, D3=B, D4=C, D5=D, D6=E, D7=F, D8=K
        botoes_n      : IN  STD_LOGIC_VECTOR(8 DOWNTO 2);
        -- Interface com o Modular ADC (adc1)
        adc_cmd_ready : IN  STD_LOGIC;
        adc_rsp_valid : IN  STD_LOGIC;
        adc_rsp_ch    : IN  STD_LOGIC_VECTOR(4 DOWNTO 0);
        adc_rsp_data  : IN  STD_LOGIC_VECTOR(11 DOWNTO 0);
        adc_cmd_ch    : OUT STD_LOGIC_VECTOR(4 DOWNTO 0);
        -- Pulsos de 1 ciclo (25 MHz) prontos para a FSM do jogo
        cmd_esq       : OUT STD_LOGIC;
        cmd_dir       : OUT STD_LOGIC;
        cmd_baixo     : OUT STD_LOGIC;
        cmd_girar     : OUT STD_LOGIC;
        cmd_start     : OUT STD_LOGIC;
        cmd_reset     : OUT STD_LOGIC;
        -- Estado contínuo para teste visual nos LEDs (Etapa 3)
        debug_leds    : OUT STD_LOGIC_VECTOR(5 DOWNTO 0)
    );
END controle_joystick;

ARCHITECTURE rtl OF controle_joystick IS
    -- Com Shield em 3.3V na entrada 0..5V da DE10-Lite: leitura vai de ~0 a ~2700 (centro ~1350)
    CONSTANT LIMIAR_BAIXO : INTEGER := 600;
    CONSTANT LIMIAR_ALTO  : INTEGER := 2100;

    -- Tempos em ciclos de 25 MHz
    CONSTANT CNT_DEBOUNCE : INTEGER := 250000;   -- 10 ms
    CONSTANT CNT_DELAY_H  : INTEGER := 5000000;  -- 200 ms antes de começar a repetir
    CONSTANT CNT_REP_H    : INTEGER := 3000000;  -- 120 ms repetição horizontal
    CONSTANT CNT_REP_V    : INTEGER := 1500000;  -- 60 ms repetição queda (soft drop)

    -- Domínio 10 MHz (ADC)
    SIGNAL sel_ch         : STD_LOGIC := '0';
    SIGNAL joy_x_val      : UNSIGNED(11 DOWNTO 0) := to_unsigned(1350, 12);
    SIGNAL joy_y_val      : UNSIGNED(11 DOWNTO 0) := to_unsigned(1350, 12);
    SIGNAL ana_esq_10m    : STD_LOGIC := '0';
    SIGNAL ana_dir_10m    : STD_LOGIC := '0';
    SIGNAL ana_baixo_10m  : STD_LOGIC := '0';
    SIGNAL ana_cima_10m   : STD_LOGIC := '0';

    -- Sincronizadores para 25 MHz (2 estágios)
    SIGNAL ana_s1, ana_s2 : STD_LOGIC_VECTOR(3 DOWNTO 0) := (others => '0');
    SIGNAL btn_s1, btn_s2 : STD_LOGIC_VECTOR(8 DOWNTO 2) := (others => '0');

    -- Debounce dos 7 botões digitais
    TYPE db_cnt_t IS ARRAY (2 TO 8) OF INTEGER RANGE 0 TO CNT_DEBOUNCE;
    SIGNAL db_cnt         : db_cnt_t := (others => 0);
    SIGNAL btn_db         : STD_LOGIC_VECTOR(8 DOWNTO 2) := (others => '0');

    -- Sinais combinados (digital OR analógico)
    SIGNAL raw_esq        : STD_LOGIC;
    SIGNAL raw_dir        : STD_LOGIC;
    SIGNAL raw_baixo      : STD_LOGIC;
    SIGNAL raw_girar      : STD_LOGIC;
    SIGNAL raw_start      : STD_LOGIC;
    SIGNAL raw_reset      : STD_LOGIC;

    -- Detectores de borda e contadores de repetição
    SIGNAL prev_esq       : STD_LOGIC := '0';
    SIGNAL prev_dir       : STD_LOGIC := '0';
    SIGNAL prev_baixo     : STD_LOGIC := '0';
    SIGNAL prev_girar     : STD_LOGIC := '0';
    SIGNAL prev_start     : STD_LOGIC := '0';
    SIGNAL prev_reset     : STD_LOGIC := '0';

    SIGNAL rep_esq        : INTEGER RANGE 0 TO CNT_DELAY_H := 0;
    SIGNAL rep_dir        : INTEGER RANGE 0 TO CNT_DELAY_H := 0;
    SIGNAL rep_baixo      : INTEGER RANGE 0 TO CNT_REP_V   := 0;
BEGIN

    -- =========================================================================
    -- 1. DOMÍNIO 10 MHz: Leitura alternada dos canais 1 (X) e 2 (Y) do ADC
    -- =========================================================================
    adc_cmd_ch <= "00001" WHEN sel_ch = '0' ELSE "00010";

    PROCESS (clk_10m, rst_n)
    BEGIN
        IF rst_n = '0' THEN
            sel_ch        <= '0';
            joy_x_val     <= to_unsigned(1350, 12);
            joy_y_val     <= to_unsigned(1350, 12);
            ana_esq_10m   <= '0';
            ana_dir_10m   <= '0';
            ana_baixo_10m <= '0';
            ana_cima_10m  <= '0';
        ELSIF rising_edge(clk_10m) THEN
            -- Alterna o próximo canal assim que o ADC aceita o comando atual
            IF adc_cmd_ready = '1' THEN
                sel_ch <= NOT sel_ch;
            END IF;

            -- Captura a amostra de acordo com o canal informado pelo ADC
            IF adc_rsp_valid = '1' THEN
                IF adc_rsp_ch = "00001" THEN
                    joy_x_val <= unsigned(adc_rsp_data);
                ELSIF adc_rsp_ch = "00010" THEN
                    joy_y_val <= unsigned(adc_rsp_data);
                END IF;
            END IF;

            -- Comparadores com zona morta central (registrados em 10 MHz)
            IF joy_x_val < LIMIAR_BAIXO THEN ana_esq_10m   <= '1'; ELSE ana_esq_10m   <= '0'; END IF;
            IF joy_x_val > LIMIAR_ALTO  THEN ana_dir_10m   <= '1'; ELSE ana_dir_10m   <= '0'; END IF;
            IF joy_y_val < LIMIAR_BAIXO THEN ana_baixo_10m <= '1'; ELSE ana_baixo_10m <= '0'; END IF;
            IF joy_y_val > LIMIAR_ALTO  THEN ana_cima_10m  <= '1'; ELSE ana_cima_10m  <= '0'; END IF;
        END IF;
    END PROCESS;

    -- =========================================================================
    -- 2. DOMÍNIO 25 MHz: Sincronização, Debounce e Geração de Pulsos
    -- =========================================================================
    -- Combinação Digital (D2..D8) + Analógico
    raw_esq   <= btn_db(5) OR ana_s2(0);             -- Botão D ou Analógico Esquerda
    raw_dir   <= btn_db(3) OR ana_s2(1);             -- Botão B ou Analógico Direita
    raw_baixo <= btn_db(4) OR ana_s2(2);             -- Botão C ou Analógico Baixo
    raw_girar <= btn_db(2) OR btn_db(8) OR ana_s2(3);-- Botão A, Botão K ou Analógico Cima
    raw_start <= btn_db(6);                          -- Botão E (Start / Pause)
    raw_reset <= btn_db(7);                          -- Botão F (Reset)

    -- Saída para conferência direta nos LEDs na Etapa 3
    debug_leds <= raw_reset & raw_start & raw_girar & raw_baixo & raw_dir & raw_esq;

    PROCESS (clk_25m, rst_n)
    BEGIN
        IF rst_n = '0' THEN
            ana_s1     <= (others => '0');
            ana_s2     <= (others => '0');
            btn_s1     <= (others => '0');
            btn_s2     <= (others => '0');
            db_cnt     <= (others => 0);
            btn_db     <= (others => '0');
            prev_esq   <= '0';
            prev_dir   <= '0';
            prev_baixo <= '0';
            prev_girar <= '0';
            prev_start <= '0';
            prev_reset <= '0';
            rep_esq    <= 0;
            rep_dir    <= 0;
            rep_baixo  <= 0;
            cmd_esq    <= '0';
            cmd_dir    <= '0';
            cmd_baixo  <= '0';
            cmd_girar  <= '0';
            cmd_start  <= '0';
            cmd_reset  <= '0';
        ELSIF rising_edge(clk_25m) THEN
            -- Sincroniza sinais vindos do ADC (10 MHz) e botões externos (invertidos: ativo-baixo -> ativo-alto)
            ana_s1 <= ana_cima_10m & ana_baixo_10m & ana_dir_10m & ana_esq_10m;
            ana_s2 <= ana_s1;
            btn_s1 <= NOT botoes_n;
            btn_s2 <= btn_s1;

            -- Filtro Debounce de 10 ms para cada botão digital
            FOR i IN 2 TO 8 LOOP
                IF btn_s2(i) /= btn_db(i) THEN
                    IF db_cnt(i) = CNT_DEBOUNCE THEN
                        btn_db(i) <= btn_s2(i);
                        db_cnt(i) <= 0;
                    ELSE
                        db_cnt(i) <= db_cnt(i) + 1;
                    END IF;
                ELSE
                    db_cnt(i) <= 0;
                END IF;
            END LOOP;

            -- Padrão dos pulsos: 0 (ficam em '1' por apenas 1 ciclo de clock)
            cmd_esq   <= '0';
            cmd_dir   <= '0';
            cmd_baixo <= '0';
            cmd_girar <= '0';
            cmd_start <= '0';
            cmd_reset <= '0';

            -- Esquerda (pulso imediato + repetição)
            IF raw_esq = '1' THEN
                IF prev_esq = '0' THEN
                    cmd_esq <= '1';
                    rep_esq <= CNT_DELAY_H;
                ELSIF rep_esq = 0 THEN
                    cmd_esq <= '1';
                    rep_esq <= CNT_REP_H;
                ELSE
                    rep_esq <= rep_esq - 1;
                END IF;
            ELSE
                rep_esq <= 0;
            END IF;
            prev_esq <= raw_esq;

            -- Direita (pulso imediato + repetição)
            IF raw_dir = '1' THEN
                IF prev_dir = '0' THEN
                    cmd_dir <= '1';
                    rep_dir <= CNT_DELAY_H;
                ELSIF rep_dir = 0 THEN
                    cmd_dir <= '1';
                    rep_dir <= CNT_REP_H;
                ELSE
                    rep_dir <= rep_dir - 1;
                END IF;
            ELSE
                rep_dir <= 0;
            END IF;
            prev_dir <= raw_dir;

            -- Baixo / Soft Drop (pulso imediato + repetição rápida)
            IF raw_baixo = '1' THEN
                IF prev_baixo = '0' THEN
                    cmd_baixo <= '1';
                    rep_baixo <= CNT_REP_V;
                ELSIF rep_baixo = 0 THEN
                    cmd_baixo <= '1';
                    rep_baixo <= CNT_REP_V;
                ELSE
                    rep_baixo <= rep_baixo - 1;
                END IF;
            ELSE
                rep_baixo <= 0;
            END IF;
            prev_baixo <= raw_baixo;

            -- Girar, Start e Reset (apenas 1 pulso por aperto, sem repetição)
            IF raw_girar = '1' AND prev_girar = '0' THEN cmd_girar <= '1'; END IF;
            IF raw_start = '1' AND prev_start = '0' THEN cmd_start <= '1'; END IF;
            IF raw_reset = '1' AND prev_reset = '0' THEN cmd_reset <= '1'; END IF;

            prev_girar <= raw_girar;
            prev_start <= raw_start;
            prev_reset <= raw_reset;
        END IF;
    END PROCESS;

END rtl;