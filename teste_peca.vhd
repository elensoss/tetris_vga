LIBRARY ieee;
USE ieee.std_logic_1164.all;
USE ieee.numeric_std.all;

ENTITY teste_peca IS
    PORT (
        clk       : IN  STD_LOGIC;
        rst_n     : IN  STD_LOGIC;
        cmd_esq   : IN  STD_LOGIC;
        cmd_dir   : IN  STD_LOGIC;
        cmd_baixo : IN  STD_LOGIC;
        cmd_girar : IN  STD_LOGIC;
        cmd_troca : IN  STD_LOGIC; -- Ligado no cmd_start (Botão E) para testar todas as 7 peças
        cmd_reset : IN  STD_LOGIC; -- Ligado no cmd_reset (Botão F) para voltar ao topo
        rom_addr  : OUT STD_LOGIC_VECTOR(4 DOWNTO 0);
        peca_x    : OUT STD_LOGIC_VECTOR(4 DOWNTO 0);
        peca_y    : OUT STD_LOGIC_VECTOR(5 DOWNTO 0);
        peca_cor  : OUT STD_LOGIC_VECTOR(2 DOWNTO 0)
    );
END teste_peca;

ARCHITECTURE rtl OF teste_peca IS
    SIGNAL x_reg    : SIGNED(4 DOWNTO 0)   := to_signed(3, 5);
    SIGNAL y_reg    : SIGNED(5 DOWNTO 0)   := to_signed(0, 6);
    SIGNAL tipo_reg : UNSIGNED(2 DOWNTO 0) := to_unsigned(1, 3);
    SIGNAL rot_reg  : UNSIGNED(1 DOWNTO 0) := to_unsigned(0, 2);
BEGIN

    PROCESS (clk, rst_n)
    BEGIN
        IF rst_n = '0' THEN
            x_reg    <= to_signed(3, 5);
            y_reg    <= to_signed(0, 6);
            tipo_reg <= to_unsigned(1, 3);
            rot_reg  <= to_unsigned(0, 2);
        ELSIF rising_edge(clk) THEN
            IF cmd_reset = '1' THEN
                x_reg   <= to_signed(3, 5);
                y_reg   <= to_signed(0, 6);
                rot_reg <= to_unsigned(0, 2);
            ELSE
                IF cmd_esq = '1' AND x_reg > to_signed(-2, 5) THEN
                    x_reg <= x_reg - 1;
                ELSIF cmd_dir = '1' AND x_reg < to_signed(9, 5) THEN
                    x_reg <= x_reg + 1;
                END IF;

                IF cmd_baixo = '1' AND y_reg < to_signed(19, 6) THEN
                    y_reg <= y_reg + 1;
                END IF;

                IF cmd_girar = '1' THEN
                    rot_reg <= rot_reg + 1;
                END IF;

                IF cmd_troca = '1' THEN
                    IF tipo_reg = to_unsigned(7, 3) THEN
                        tipo_reg <= to_unsigned(1, 3);
                    ELSE
                        tipo_reg <= tipo_reg + 1;
                    END IF;
                END IF;
            END IF;
        END IF;
    END PROCESS;

    rom_addr <= std_logic_vector(tipo_reg) & std_logic_vector(rot_reg);
    peca_x   <= std_logic_vector(x_reg);
    peca_y   <= std_logic_vector(y_reg);
    peca_cor <= std_logic_vector(tipo_reg);

END rtl;