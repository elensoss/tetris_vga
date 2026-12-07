LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.numeric_std.all;

-- Placar + Nivel + LEDs do Tetris (Etapa 6)
--  * Pontuacao em BCD (6 digitos) -> HEX5..HEX0   (pontuacao classica do NES)
--        1 linha = 40 x (nivel+1)      2 linhas = 100 x (nivel+1)
--        3 linhas = 300 x (nivel+1)    4 linhas (Tetris) = 1200 x (nivel+1)
--    Como todos os valores sao multiplos de 10, soma-se em "dezenas":
--    o placar fica pendente em 'pend' e e drenado 1 por clock direto nos
--    digitos BCD (sem conversor binario->BCD, sem divisor).
--  * Nivel 0..9: sobe a cada 10 linhas. Vai para o datapath (nivel_in)
--    e controla a velocidade de queda.
--  * LEDR[9..0]: barra de nivel (nivel+1 LEDs acesos).
--    Ao limpar 4 linhas de uma vez, os 10 LEDs piscam e voltam ao nivel.
ENTITY placar_tetris IS
    PORT (
        clk               : IN  STD_LOGIC;                      -- 25 MHz (mesmo do jogo)
        rst_n             : IN  STD_LOGIC;                      -- SW[0]
        novo_jogo_stb     : IN  STD_LOGIC;                      -- do datapath
        linhas_limpas_stb : IN  STD_LOGIC;                      -- do datapath
        linhas_limpas_qtd : IN  STD_LOGIC_VECTOR(2 DOWNTO 0);   -- do datapath
        nivel_out         : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);   -- -> datapath.nivel_in e render.nivel_in
        faltam_out        : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);   -- linhas p/ o proximo nivel (1..10) -> render
        -- Displays da DE10-Lite (ativos em '0'; bit 7 = ponto decimal)
        hex0              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        hex1              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        hex2              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        hex3              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        hex4              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        hex5              : OUT STD_LOGIC_VECTOR(7 DOWNTO 0);
        ledr              : OUT STD_LOGIC_VECTOR(9 DOWNTO 0)
    );
END placar_tetris;

ARCHITECTURE rtl OF placar_tetris IS
    CONSTANT BLINK_HALF : INTEGER := 2500000;   -- 100 ms a 25 MHz

    TYPE bcd_t IS ARRAY (0 TO 5) OF UNSIGNED(3 DOWNTO 0);
    SIGNAL dig       : bcd_t := (OTHERS => (OTHERS => '0'));  -- dig(0) = unidades
    SIGNAL pend      : INTEGER RANGE 0 TO 4095 := 0;          -- dezenas ainda a somar
    SIGNAL nivel     : INTEGER RANGE 0 TO 9 := 0;
    SIGNAL acum      : INTEGER RANGE 0 TO 9 := 0;             -- linhas no nivel atual
    SIGNAL blink_cnt : INTEGER RANGE 0 TO 11 := 0;
    SIGNAL blink_tmr : INTEGER RANGE 0 TO BLINK_HALF := 0;
    SIGNAL blink_on  : STD_LOGIC := '0';

    -- Decodificador 7 segmentos (ativo em '0'): bit7=dp, bit6=g ... bit0=a
    FUNCTION seg7 (d : UNSIGNED(3 DOWNTO 0)) RETURN STD_LOGIC_VECTOR IS
    BEGIN
        CASE to_integer(d) IS
            WHEN 0 => RETURN x"C0";
            WHEN 1 => RETURN x"F9";
            WHEN 2 => RETURN x"A4";
            WHEN 3 => RETURN x"B0";
            WHEN 4 => RETURN x"99";
            WHEN 5 => RETURN x"92";
            WHEN 6 => RETURN x"82";
            WHEN 7 => RETURN x"F8";
            WHEN 8 => RETURN x"80";
            WHEN 9 => RETURN x"90";
            WHEN OTHERS => RETURN x"FF";
        END CASE;
    END FUNCTION;
BEGIN

    nivel_out  <= std_logic_vector(to_unsigned(nivel, 4));
    faltam_out <= std_logic_vector(to_unsigned(10 - acum, 4));

    hex0 <= seg7(dig(0));
    hex1 <= seg7(dig(1));
    hex2 <= seg7(dig(2));
    hex3 <= seg7(dig(3));
    hex4 <= seg7(dig(4));
    hex5 <= seg7(dig(5));

    -- Barra de nivel / efeito de Tetris
    PROCESS (nivel, blink_cnt, blink_on)
    BEGIN
        IF blink_cnt > 0 AND blink_on = '1' THEN
            ledr <= (OTHERS => '1');
        ELSE
            FOR i IN 0 TO 9 LOOP
                IF i <= nivel THEN ledr(i) <= '1'; ELSE ledr(i) <= '0'; END IF;
            END LOOP;
        END IF;
    END PROCESS;

    PROCESS (clk, rst_n)
        VARIABLE v_dig  : bcd_t;
        VARIABLE v_pend : INTEGER RANGE 0 TO 4095;
        VARIABLE c      : STD_LOGIC;
        VARIABLE q      : INTEGER RANGE 0 TO 7;
        VARIABLE base   : INTEGER RANGE 0 TO 120;
    BEGIN
        IF rst_n = '0' THEN
            dig       <= (OTHERS => (OTHERS => '0'));
            pend      <= 0;
            nivel     <= 0;
            acum      <= 0;
            blink_cnt <= 0;
            blink_tmr <= 0;
            blink_on  <= '0';
        ELSIF rising_edge(clk) THEN
            IF novo_jogo_stb = '1' THEN
                dig       <= (OTHERS => (OTHERS => '0'));
                pend      <= 0;
                nivel     <= 0;
                acum      <= 0;
                blink_cnt <= 0;
                blink_tmr <= 0;
                blink_on  <= '0';
            ELSE
                v_dig  := dig;
                v_pend := pend;

                -- 1) Drena 1 "dezena" pendente por clock nos digitos BCD
                IF v_pend > 0 THEN
                    v_pend := v_pend - 1;
                    c := '1';
                    FOR i IN 1 TO 5 LOOP
                        IF c = '1' THEN
                            IF v_dig(i) = 9 THEN
                                v_dig(i) := (OTHERS => '0');
                            ELSE
                                v_dig(i) := v_dig(i) + 1;
                                c := '0';
                            END IF;
                        END IF;
                    END LOOP;
                    IF c = '1' THEN   -- estouro: trava em 999990
                        v_dig := (OTHERS => to_unsigned(9, 4));
                        v_dig(0) := (OTHERS => '0');
                    END IF;
                END IF;

                -- 2) Linhas limpas: pontos (em dezenas) + nivel + efeito Tetris
                IF linhas_limpas_stb = '1' THEN
                    q := to_integer(unsigned(linhas_limpas_qtd));
                    CASE q IS
                        WHEN 1      => base := 4;
                        WHEN 2      => base := 10;
                        WHEN 3      => base := 30;
                        WHEN 4      => base := 120;
                        WHEN OTHERS => base := 0;
                    END CASE;
                    v_pend := v_pend + base * (nivel + 1);

                    IF acum + q >= 10 THEN
                        acum <= acum + q - 10;
                        IF nivel < 9 THEN nivel <= nivel + 1; END IF;
                    ELSE
                        acum <= acum + q;
                    END IF;

                    IF q = 4 THEN
                        blink_cnt <= 11;
                        blink_tmr <= 0;
                        blink_on  <= '1';
                    END IF;
                ELSIF blink_cnt > 0 THEN
                    -- 3) Pisca-pisca: 11 trocas de 100 ms, termina apagado
                    IF blink_tmr = BLINK_HALF - 1 THEN
                        blink_tmr <= 0;
                        blink_on  <= NOT blink_on;
                        blink_cnt <= blink_cnt - 1;
                    ELSE
                        blink_tmr <= blink_tmr + 1;
                    END IF;
                END IF;

                dig  <= v_dig;
                pend <= v_pend;
            END IF;
        END IF;
    END PROCESS;

END rtl;