// Contenido de referencia de las memorias del modelo de cartucho.
// Se incluye dentro de los módulos (modelos y testbenches) que lo usan.
//
// flash_patron: depende del banco (a[22:14]) para que leer un banco
// equivocado dé un dato distinto en el mismo offset.

function [7:0] flash_patron;
    input [22:0] a;
    flash_patron = a[7:0] ^ a[15:8] ^ {a[22:16], 1'b0} ^ 8'hA5;
endfunction

function [7:0] fram_patron;
    input [16:0] a;
    fram_patron = a[7:0] ^ a[15:8] ^ {7'd0, a[16]} ^ 8'h3C;
endfunction
