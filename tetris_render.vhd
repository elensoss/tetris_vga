LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.numeric_std.all;

ENTITY tetris_render IS
    PORT (
        coluna      : IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
        linha       : IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
        vid_display : IN  STD_LOGIC;
        -- Interface com a Porta B da RAM do tabuleiro
        ram_addr_b  : OUT STD_LOGIC_VECTOR(8 DOWNTO 0);
        ram_data_b  : IN  STD_LOGIC_VECTOR(3 DOWNTO 0);
        -- Interface da peça ativa
        peca_x      : IN  STD_LOGIC_VECTOR(4 DOWNTO 0); -- Signed (-16..15)
        peca_y      : IN  STD_LOGIC_VECTOR(5 DOWNTO 0); -- Signed (-32..31)
        peca_cor    : IN  STD_LOGIC_VECTOR(2 DOWNTO 0); -- 1..7
        peca_mask   : IN  STD_LOGIC_VECTOR(15 DOWNTO 0);-- Máscara 4x4 vinda da ROM
        -- Saídas de cor para o VGA_drvr
        red_out     : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);
        green_out   : OUT STD_LOGIC_VECTOR(3 DOWNTO 0);
        blue_out    : OUT STD_LOGIC_VECTOR(3 DOWNTO 0)
    );
END tetris_render;

ARCHITECTURE rtl OF tetris_render IS
    CONSTANT BOARD_X0 : INTEGER := 240;
    CONSTANT BOARD_X1 : INTEGER := 399;
    CONSTANT BOARD_Y0 : INTEGER := 80;
    CONSTANT BOARD_Y1 : INTEGER := 399;
    CONSTANT BORDER_W : INTEGER := 4;
BEGIN

    PROCESS (coluna, linha, vid_display, ram_data_b, peca_x, peca_y, peca_cor, peca_mask)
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
    BEGIN
        x := to_integer(unsigned(coluna));
        y := to_integer(unsigned(linha));

        -- Look-ahead de 1 pixel em X para compensar a latência da Block RAM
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

                -- Sobrepõe a peça ativa se o pixel atual cair dentro da caixa 4x4 dela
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
                    -- Célula vazia com grade discreta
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
                    -- Paleta das 7 peças
                    CASE to_integer(color_id) IS
                        WHEN 1 => r := to_unsigned(0,4);  g := to_unsigned(15,4); b := to_unsigned(15,4); -- I: Ciano
                        WHEN 2 => r := to_unsigned(0,4);  g := to_unsigned(0,4);  b := to_unsigned(15,4); -- J: Azul
                        WHEN 3 => r := to_unsigned(15,4); g := to_unsigned(9,4);  b := to_unsigned(0,4);  -- L: Laranja
                        WHEN 4 => r := to_unsigned(15,4); g := to_unsigned(15,4); b := to_unsigned(0,4);  -- O: Amarelo
                        WHEN 5 => r := to_unsigned(0,4);  g := to_unsigned(15,4); b := to_unsigned(0,4);  -- S: Verde
                        WHEN 6 => r := to_unsigned(11,4); g := to_unsigned(0,4);  b := to_unsigned(15,4); -- T: Roxo
                        WHEN 7 => r := to_unsigned(15,4); g := to_unsigned(0,4);  b := to_unsigned(0,4);  -- Z: Vermelho
                        WHEN OTHERS => r := to_unsigned(15,4); g := to_unsigned(15,4); b := to_unsigned(15,4);
                    END CASE;

                    -- Chanfro 3D de 2 pixels
                    IF (sub_x >= 14 OR sub_y >= 14) THEN
                        r := '0' & r(3 DOWNTO 1);
                        g := '0' & g(3 DOWNTO 1);
                        b := '0' & b(3 DOWNTO 1);
                    ELSIF (sub_x <= 1 OR sub_y <= 1) THEN
                        r := '1' & r(3 DOWNTO 1);
                        g := '1' & g(3 DOWNTO 1);
                        b := '1' & b(3 DOWNTO 1);
                    END IF;
                END IF;

            -- 2) Moldura externa do tabuleiro
            ELSIF (x >= BOARD_X0 - BORDER_W AND x <= BOARD_X1 + BORDER_W AND
                   y >= BOARD_Y0 - BORDER_W AND y <= BOARD_Y1 + BORDER_W) THEN
                r := to_unsigned(12, 4);
                g := to_unsigned(12, 4);
                b := to_unsigned(13, 4);

            -- 3) Fundo fora do tabuleiro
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