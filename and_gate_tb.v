`timescale 1ns/1ps

module andgate_tb;

    reg  a, b;
    wire y;
    integer errors = 0;

    andgate dut (.a(a), .b(b), .y(y));

    // The checker: compare actual output against what we expect
    task check(input expected);
        begin
            if (y !== expected) begin
                $display("FAIL: a=%b b=%b -> y=%b (expected %b)", a, b, y, expected);
                errors = errors + 1;
            end else begin
                $display("PASS: a=%b b=%b -> y=%b", a, b, y);
            end
        end
    endtask

    initial begin
        a = 0; b = 0; #10 check(0);
        a = 0; b = 1; #10 check(0);
        a = 1; b = 0; #10 check(0);
        a = 1; b = 1; #10 check(1);

        if (errors == 0) $display("\n=== ALL TESTS PASSED ===");
        else             $display("\n=== %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
