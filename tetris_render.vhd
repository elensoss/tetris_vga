LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.numeric_std.all;

-- Renderizador do Tetris (VGA 640x480)
--  * Tabuleiro 10x20 (celulas 16x16) lido da Porta B da RAM + peca ativa por cima
--  * Painel a direita: PROXIMA peca, NIVEL e quantas LINHAS faltam para o proximo nivel
ENTITY tetris_render IS
    PORT (
        coluna      : IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
        linha       : IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
        vid_display : IN  STD_LOGIC;
        -- Interface com a Porta B da RAM do tabuleiro
        ram_addr_b  : OUT STD_LOGIC_VECTOR(8 DOWNTO 0);
        ram_data_b  : IN  STD_LOGIC_VECTOR(3 DOWNTO 0);
        -- Interface da peca ativa
        peca_x      : IN  STD_LOGIC_VECTOR(4 DOWNTO 0); -- Signed (-16..15)
        peca_y      : IN  STD_LOGIC_VECTOR(5 DOWNTO 0); -- Signed (-32..31)
        peca_cor    : IN  STD_LOGIC_VECTOR(2 DOWNTO 0); -- 1..7
        peca_mask   : IN  STD_LOGIC_VECTOR(15 DOWNTO 0);-- Mascara 4x4 vinda da ROM
        -- Painel lateral
        prox_tipo   : IN  STD_LOGIC_VECTOR(2 DOWNTO 0); -- proxima peca (1..7, 0 = nenhuma)
        nivel_in    : IN  STD_LOGIC_VECTOR(3 DOWNTO 0); -- nivel 0..9 (mostrado como 1..10)
        faltam_in   : IN  STD_LOGIC_VECTOR(3 DOWNTO 0); -- linhas que faltam p/ proximo nivel (1..10)
        -- Saidas de cor para o VGA_drvr
        red_out     : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);
        green_out   : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);
        blue_out    : OUT STD_LOGIC_VECTOR(3 DOWNTO 0)
    );
END tetris_render;

ARCHITECTURE rtl OF tetris_render IS
    -- Tabuleiro 10x20, celulas 16x16 px (160x320 px), centralizado
    CONSTANT BOARD_X0 : INTEGER := 240;
    CONSTANT BOARD_X1 : INTEGER := 399;
    CONSTANT BOARD_Y0 : INTEGER := 80;
    CONSTANT BOARD_Y1 : INTEGER := 399;
    CONSTANT BORDER_W : INTEGER := 4;

    -- Painel lateral
    CONSTANT TXT_X0   : INTEGER := 432;   -- inicio dos textos (cada caractere = 16x16 px)
    CONSTANT TXT_W    : INTEGER := 144;   -- 9 caracteres
    CONSTANT L0_Y     : INTEGER := 96;    -- "PROXIMA"
    CONSTANT L1_Y     : INTEGER := 232;   -- "NIVEL  n"
    CONSTANT L2_Y     : INTEGER := 272;   -- "FALTAM nn"
    CONSTANT L3_Y     : INTEGER := 296;   -- "LINHAS"
    CONSTANT PV_X0    : INTEGER := 456;   -- caixa 4x4 da proxima peca (64x64 px)
    CONSTANT PV_Y0    : INTEGER := 128;
    CONSTANT PV_X1    : INTEGER := PV_X0 + 63;
    CONSTANT PV_Y1    : INTEGER := PV_Y0 + 63;

    -- Codigos dos caracteres: 0..9 = digitos
    CONSTANT C_A  : INTEGER := 10;  CONSTANT C_E  : INTEGER := 11;
    CONSTANT C_F  : INTEGER := 12;  CONSTANT C_H  : INTEGER := 13;
    CONSTANT C_I  : INTEGER := 14;  CONSTANT C_L  : INTEGER := 15;
    CONSTANT C_M  : INTEGER := 16;  CONSTANT C_N  : INTEGER := 17;
    CONSTANT C_O  : INTEGER := 18;  CONSTANT C_P  : INTEGER := 19;
    CONSTANT C_R  : INTEGER := 20;  CONSTANT C_S  : INTEGER := 21;
    CONSTANT C_T  : INTEGER := 22;  CONSTANT C_V  : INTEGER := 23;
    CONSTANT C_X  : INTEGER := 24;  CONSTANT C_SP : INTEGER := 25;

    -- Fonte 5x7 (7 linhas por caractere, 5 bits por linha, bit 4 = esquerda)
    TYPE font_t IS ARRAY (0 TO 25 * 7 - 1) OF STD_LOGIC_VECTOR(4 DOWNTO 0);
    CONSTANT FONT : font_t := (
            "01110",
            "10001",
            "10011",
            "10101",
            "11001",
            "10001",
            "01110",
            "00100",
            "01100",
            "00100",
            "00100",
            "00100",
            "00100",
            "01110",
            "01110",
            "10001",
            "00001",
            "00010",
            "00100",
            "01000",
            "11111",
            "11110",
            "00001",
            "00001",
            "01110",
            "00001",
            "00001",
            "11110",
            "00010",
            "00110",
            "01010",
            "10010",
            "11111",
            "00010",
            "00010",
            "11111",
            "10000",
            "11110",
            "00001",
            "00001",
            "10001",
            "01110",
            "00110",
            "01000",
            "10000",
            "11110",
            "10001",
            "10001",
            "01110",
            "11111",
            "00001",
            "00010",
            "00100",
            "01000",
            "01000",
            "01000",
            "01110",
            "10001",
            "10001",
            "01110",
            "10001",
            "10001",
            "01110",
            "01110",
            "10001",
            "10001",
            "01111",
            "00001",
            "00010",
            "01100",
            "01110",
            "10001",
            "10001",
            "11111",
            "10001",
            "10001",
            "10001",
            "11111",
            "10000",
            "10000",
            "11110",
            "10000",
            "10000",
            "11111",
            "11111",
            "10000",
            "10000",
            "11110",
            "10000",
            "10000",
            "10000",
            "10001",
            "10001",
            "10001",
            "11111",
            "10001",
            "10001",
            "10001",
            "01110",
            "00100",
            "00100",
            "00100",
            "00100",
            "00100",
            "01110",
            "10000",
            "10000",
            "10000",
            "10000",
            "10000",
            "10000",
            "11111",
            "10001",
            "11011",
            "10101",
            "10101",
            "10001",
            "10001",
            "10001",
            "10001",
            "11001",
            "10101",
            "10011",
            "10001",
            "10001",
            "10001",
            "01110",
            "10001",
            "10001",
            "10001",
            "10001",
            "10001",
            "01110",
            "11110",
            "10001",
            "10001",
            "11110",
            "10000",
            "10000",
            "10000",
            "11110",
            "10001",
            "10001",
            "11110",
            "10100",
            "10010",
            "10001",
            "01111",
            "10000",
            "10000",
            "01110",
            "00001",
            "00001",
            "11110",
            "11111",
            "00100",
            "00100",
            "00100",
            "00100",
            "00100",
            "00100",
            "10001",
            "10001",
            "10001",
            "10001",
            "10001",
            "01010",
            "00100",
            "10001",
            "10001",
            "01010",
            "00100",
            "01010",
            "10001",
            "10001"
    );

    -- Pixel (sx, sy) de um caractere desenhado em escala 2x (celula 16x16)
    FUNCTION char_pixel (code : INTEGER; sx : INTEGER; sy : INTEGER) RETURN BOOLEAN IS
        VARIABLE ix, iy : INTEGER RANGE 0 TO 7;
    BEGIN
        IF code >= 25 THEN
            RETURN FALSE;
        END IF;
        ix := sx / 2;
        iy := sy / 2;
        IF ix > 4 OR iy > 6 THEN
            RETURN FALSE;
        END IF;
        RETURN FONT(code * 7 + iy)(4 - ix) = '1';
    END FUNCTION;

    -- Mascara 4x4 de cada peca na rotacao 0 (igual a rom_pecas)
    FUNCTION mask_rot0 (t : INTEGER) RETURN STD_LOGIC_VECTOR IS
    BEGIN
        CASE t IS
            WHEN 1      => RETURN x"0F00";  -- I
            WHEN 2      => RETURN x"8E00";  -- J
            WHEN 3      => RETURN x"2E00";  -- L
            WHEN 4      => RETURN x"6600";  -- O
            WHEN 5      => RETURN x"6C00";  -- S
            WHEN 6      => RETURN x"4E00";  -- T
            WHEN 7      => RETURN x"C600";  -- Z
            WHEN OTHERS => RETURN x"0000";
        END CASE;
    END FUNCTION;

    -- Cor (r & g & b, 4 bits cada) de uma celula preenchida, ja com chanfro 3D
    FUNCTION piece_rgb (id : INTEGER; sx : INTEGER; sy : INTEGER) RETURN UNSIGNED IS
        VARIABLE r, g, b : UNSIGNED(3 DOWNTO 0);
    BEGIN
        CASE id IS
            WHEN 1 => r := to_unsigned(0,4);  g := to_unsigned(15,4); b := to_unsigned(15,4); -- I: Ciano
            WHEN 2 => r := to_unsigned(0,4);  g := to_unsigned(0,4);  b := to_unsigned(15,4); -- J: Azul
            WHEN 3 => r := to_unsigned(15,4); g := to_unsigned(9,4);  b := to_unsigned(0,4);  -- L: Laranja
            WHEN 4 => r := to_unsigned(15,4); g := to_unsigned(15,4); b := to_unsigned(0,4);  -- O: Amarelo
            WHEN 5 => r := to_unsigned(0,4);  g := to_unsigned(15,4); b := to_unsigned(0,4);  -- S: Verde
            WHEN 6 => r := to_unsigned(11,4); g := to_unsigned(0,4);  b := to_unsigned(15,4); -- T: Roxo
            WHEN 7 => r := to_unsigned(15,4); g := to_unsigned(0,4);  b := to_unsigned(0,4);  -- Z: Vermelho
            WHEN OTHERS => r := to_unsigned(15,4); g := to_unsigned(15,4); b := to_unsigned(15,4);
        END CASE;
        IF (sx >= 14 OR sy >= 14) THEN          -- sombra (embaixo/direita)
            r := '0' & r(3 DOWNTO 1);
            g := '0' & g(3 DOWNTO 1);
            b := '0' & b(3 DOWNTO 1);
        ELSIF (sx <= 1 OR sy <= 1) THEN         -- brilho (em cima/esquerda)
            r := '1' & r(3 DOWNTO 1);
            g := '1' & g(3 DOWNTO 1);
            b := '1' & b(3 DOWNTO 1);
        END IF;
        RETURN r & g & b;
    END FUNCTION;

    -- Caractere (codigo) da linha de texto 'ln' na coluna 'col'
    FUNCTION text_char (ln : INTEGER; col : INTEGER; lvl : INTEGER; fal : INTEGER) RETURN INTEGER IS
    BEGIN
        CASE ln IS
            WHEN 0 =>   -- "PROXIMA"
                CASE col IS
                    WHEN 0 => RETURN C_P;  WHEN 1 => RETURN C_R;  WHEN 2 => RETURN C_O;
                    WHEN 3 => RETURN C_X;  WHEN 4 => RETURN C_I;  WHEN 5 => RETURN C_M;
                    WHEN 6 => RETURN C_A;  WHEN OTHERS => RETURN C_SP;
                END CASE;
            WHEN 1 =>   -- "NIVEL  nn"
                CASE col IS
                    WHEN 0 => RETURN C_N;  WHEN 1 => RETURN C_I;  WHEN 2 => RETURN C_V;
                    WHEN 3 => RETURN C_E;  WHEN 4 => RETURN C_L;
                    WHEN 6 => IF lvl >= 10 THEN RETURN lvl / 10; ELSE RETURN C_SP; END IF;
                    WHEN 7 => RETURN lvl MOD 10;
                    WHEN OTHERS => RETURN C_SP;
                END CASE;
            WHEN 2 =>   -- "FALTAM nn"
                CASE col IS
                    WHEN 0 => RETURN C_F;  WHEN 1 => RETURN C_A;  WHEN 2 => RETURN C_L;
                    WHEN 3 => RETURN C_T;  WHEN 4 => RETURN C_A;  WHEN 5 => RETURN C_M;
                    WHEN 7 => IF fal >= 10 THEN RETURN fal / 10; ELSE RETURN C_SP; END IF;
                    WHEN 8 => RETURN fal MOD 10;
                    WHEN OTHERS => RETURN C_SP;
                END CASE;
            WHEN OTHERS =>   -- "LINHAS"
                CASE col IS
                    WHEN 0 => RETURN C_L;  WHEN 1 => RETURN C_I;  WHEN 2 => RETURN C_N;
                    WHEN 3 => RETURN C_H;  WHEN 4 => RETURN C_A;  WHEN 5 => RETURN C_S;
                    WHEN OTHERS => RETURN C_SP;
                END CASE;
        END CASE;
        RETURN C_SP;
    END FUNCTION;
BEGIN

    PROCESS (coluna, linha, vid_display, ram_data_b, peca_x, peca_y, peca_cor, peca_mask,
             prox_tipo, nivel_in, faltam_in)
        VARIABLE x, y       : INTEGER RANGE 0 TO 1023;
        VARIABLE rel_x      : UNSIGNED(7 DOWNTO 0);
        VARIABLE next_rel_x : UNSIGNED(7 DOWNTO 0);
        VARIABLE rel_y      : UNSIGNED(8 DOWNTO 0);
        VARIABLE grid_col   : INTEGER RANGE 0 TO 15;
        VARIABLE grid_row   : INTEGER RANGE 0 TO 31;
        VARIABLE sub_x      : INTEGER RANGE 0 TO 15;
        VARIABLE sub_y      : INTEGER RANGE 0 TO 15;
        VARIABLE px         : INTEGER RANGE -16 TO 15;
        VARIABLE py         : INTEGER RANGE -32 TO 31;
        VARIABLE bit_idx    : INTEGER RANGE 0 TO 15;
        VARIABLE color_id   : UNSIGNED(3 DOWNTO 0);
        VARIABLE r, g, b    : UNSIGNED(3 DOWNTO 0);
        VARIABLE rgb        : UNSIGNED(11 DOWNTO 0);
        -- painel
        VARIABLE pv_mask    : STD_LOGIC_VECTOR(15 DOWNTO 0);
        VARIABLE pv_col     : INTEGER RANGE 0 TO 3;
        VARIABLE pv_row     : INTEGER RANGE 0 TO 3;
        VARIABLE tx         : INTEGER RANGE 0 TO 1023;
        VARIABLE t_ln       : INTEGER RANGE 0 TO 3;
        VARIABLE t_col      : INTEGER RANGE 0 TO 15;
        VARIABLE t_sx       : INTEGER RANGE 0 TO 15;
        VARIABLE t_sy       : INTEGER RANGE 0 TO 15;
        VARIABLE t_code     : INTEGER RANGE 0 TO 63;
        VARIABLE lvl        : INTEGER RANGE 0 TO 31;
        VARIABLE fal        : INTEGER RANGE 0 TO 31;
        VARIABLE in_text    : BOOLEAN;
    BEGIN
        x := to_integer(unsigned(coluna));
        y := to_integer(unsigned(linha));

        -- Look-ahead de 1 pixel em X para compensar a latencia da Block RAM
        IF (x >= BOARD_X0 - 1 AND x <= BOARD_X1 - 1 AND y >= BOARD_Y0 AND y <= BOARD_Y1) THEN
            next_rel_x := to_unsigned((x + 1) - BOARD_X0, 8);
            rel_y      := to_unsigned(y - BOARD_Y0, 9);
            ram_addr_b <= std_logic_vector(rel_y(8 DOWNTO 4)) & std_logic_vector(next_rel_x(7 DOWNTO 4));
        ELSE
            ram_addr_b <= (others => '0');
        END IF;

        r := (others => '0');
        g := (others => '0');
        b := (others => '0');

        lvl := to_integer(unsigned(nivel_in)) + 1;   -- mostra 1..10
        fal := to_integer(unsigned(faltam_in));

        -- Texto do painel: descobre linha/coluna/pixel do caractere
        in_text := FALSE;
        t_ln := 0; t_col := 0; t_sx := 0; t_sy := 0;
        IF x >= TXT_X0 AND x < TXT_X0 + TXT_W THEN
            tx := x - TXT_X0;
            t_col := tx / 16;
            t_sx  := tx MOD 16;
            IF y >= L0_Y AND y < L0_Y + 16 THEN
                in_text := TRUE; t_ln := 0; t_sy := y - L0_Y;
            ELSIF y >= L1_Y AND y < L1_Y + 16 THEN
                in_text := TRUE; t_ln := 1; t_sy := y - L1_Y;
            ELSIF y >= L2_Y AND y < L2_Y + 16 THEN
                in_text := TRUE; t_ln := 2; t_sy := y - L2_Y;
            ELSIF y >= L3_Y AND y < L3_Y + 16 THEN
                in_text := TRUE; t_ln := 3; t_sy := y - L3_Y;
            END IF;
        END IF;

        IF vid_display = '1' THEN
            -- 1) Interior do tabuleiro 10x20
            IF (x >= BOARD_X0 AND x <= BOARD_X1 AND y >= BOARD_Y0 AND y <= BOARD_Y1) THEN
                rel_x    := to_unsigned(x - BOARD_X0, 8);
                rel_y    := to_unsigned(y - BOARD_Y0, 9);
                grid_col := to_integer(rel_x(7 DOWNTO 4));
                grid_row := to_integer(rel_y(8 DOWNTO 4));
                sub_x    := to_integer(rel_x(3 DOWNTO 0));
                sub_y    := to_integer(rel_y(3 DOWNTO 0));

                -- Primeiro pega a cor dos blocos fixos na RAM
                color_id := unsigned(ram_data_b);

                -- Sobrepoe a peca ativa se o pixel atual cair dentro da caixa 4x4 dela
                px := to_integer(signed(peca_x));
                py := to_integer(signed(peca_y));
                IF (grid_col >= px AND grid_col < px + 4 AND
                    grid_row >= py AND grid_row < py + 4) THEN
                    bit_idx := 15 - ((grid_row - py) * 4 + (grid_col - px));
                    IF peca_mask(bit_idx) = '1' THEN
                        color_id := unsigned('0' & peca_cor);
                    END IF;
                END IF;

                IF color_id = 0 THEN
                    -- Celula vazia com grade discreta
                    IF (sub_x = 0 OR sub_y = 0) THEN
                        r := to_unsigned(2, 4);
                        g := to_unsigned(2, 4);
                        b := to_unsigned(3, 4);
                    ELSE
                        r := to_unsigned(0, 4);
                        g := to_unsigned(0, 4);
                        b := to_unsigned(1, 4);
                    END IF;
                ELSE
                    rgb := piece_rgb(to_integer(color_id), sub_x, sub_y);
                    r := rgb(11 DOWNTO 8);
                    g := rgb(7 DOWNTO 4);
                    b := rgb(3 DOWNTO 0);
                END IF;

            -- 2) Moldura externa do tabuleiro
            ELSIF (x >= BOARD_X0 - BORDER_W AND x <= BOARD_X1 + BORDER_W AND
                   y >= BOARD_Y0 - BORDER_W AND y <= BOARD_Y1 + BORDER_W) THEN
                r := to_unsigned(12, 4);
                g := to_unsigned(12, 4);
                b := to_unsigned(13, 4);

            -- 3) Caixa da proxima peca (interior)
            ELSIF (x >= PV_X0 AND x <= PV_X1 AND y >= PV_Y0 AND y <= PV_Y1) THEN
                rel_x   := to_unsigned(x - PV_X0, 8);
                rel_y   := to_unsigned(y - PV_Y0, 9);
                pv_col  := to_integer(rel_x(5 DOWNTO 4));
                pv_row  := to_integer(rel_y(5 DOWNTO 4));
                sub_x   := to_integer(rel_x(3 DOWNTO 0));
                sub_y   := to_integer(rel_y(3 DOWNTO 0));
                pv_mask := mask_rot0(to_integer(unsigned(prox_tipo)));
                IF pv_mask(15 - (pv_row * 4 + pv_col)) = '1' THEN
                    rgb := piece_rgb(to_integer(unsigned(prox_tipo)), sub_x, sub_y);
                    r := rgb(11 DOWNTO 8);
                    g := rgb(7 DOWNTO 4);
                    b := rgb(3 DOWNTO 0);
                ELSE
                    r := to_unsigned(0, 4);
                    g := to_unsigned(0, 4);
                    b := to_unsigned(1, 4);
                END IF;

            -- 4) Moldura da caixa da proxima peca
            ELSIF (x >= PV_X0 - BORDER_W AND x <= PV_X1 + BORDER_W AND
                   y >= PV_Y0 - BORDER_W AND y <= PV_Y1 + BORDER_W) THEN
                r := to_unsigned(12, 4);
                g := to_unsigned(12, 4);
                b := to_unsigned(13, 4);

            -- 5) Textos do painel
            ELSIF in_text THEN
                t_code := text_char(t_ln, t_col, lvl, fal);
                IF char_pixel(t_code, t_sx, t_sy) THEN
                    IF (t_ln = 1 AND t_col >= 6) OR (t_ln = 2 AND t_col >= 7) THEN
                        r := to_unsigned(15, 4);   -- valores em amarelo
                        g := to_unsigned(15, 4);
                        b := to_unsigned(0, 4);
                    ELSE
                        r := to_unsigned(12, 4);   -- rotulos em cinza claro
                        g := to_unsigned(12, 4);
                        b := to_unsigned(13, 4);
                    END IF;
                ELSE
                    r := to_unsigned(1, 4);
                    g := to_unsigned(1, 4);
                    b := to_unsigned(2, 4);
                END IF;

            -- 6) Fundo fora do tabuleiro
            ELSE
                r := to_unsigned(1, 4);
                g := to_unsigned(1, 4);
                b := to_unsigned(2, 4);
            END IF;
        END IF;

        red_out   <= std_logic_vector(r);
        green_out <= std_logic_vector(g);
        blue_out  <= std_logic_vector(b);
    END PROCESS;

END rtl;