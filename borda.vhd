LIBRARY ieee;
USE ieee.std_logic_1164.all; 
USE ieee.std_logic_unsigned.ALL;

ENTITY borda IS 
	PORT
	(
		vertical: IN STD_LOGIC_VECTOR(3 DOWNTO 0);
		horizontal: IN STD_LOGIC_VECTOR(3 DOWNTO 0);
		coluna :  IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
		linha :  IN  STD_LOGIC_VECTOR(9 DOWNTO 0);
		a :  OUT  STD_LOGIC
	);
END borda;

ARCHITECTURE borda OF borda IS 
begin

process (coluna, linha, vertical, horizontal)
begin
if (((coluna = ("000000" & vertical + 10) OR coluna = ("000000" & vertical +10) + 50) AND 
		     (linha > ("000000" & horizontal +10) AND linha < ("000000" & horizontal+10) + 50)) OR 
		    ((linha = ("000000" & horizontal+10) OR linha = ("000000" & horizontal+10) + 50) AND (coluna > ("000000" & vertical+10) AND coluna < ("000000" & vertical+10) + 50))) THEN 
			
			a <= '1';
else  
			a <= '0';
end if;

end process;

END borda;