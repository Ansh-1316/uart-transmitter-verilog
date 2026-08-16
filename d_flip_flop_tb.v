`timescale 1ns/1ps

module dff_tb;

    reg  clk = 0, rst_n = 1, d = 0;
    wire q;
    integer errors = 0;

    dff dut (.clk(clk), .rst_n(rst_n), .d(d), .q(q));

    always #5 clk = ~clk;

    task check(input expected, input [255:0] label);
        begin
            if (q !== expected) begin
                $display("FAIL @%0t : %0s -- expected %b, got %b", $time, label, expected, q);
                errors = errors + 1;
            end else begin
                $display("PASS @%0t : %0s", $time, label);
            end
        end
    endtask

    initial begin
        #1 rst_n = 0;
        #2 check(0, "reset clears q");

        rst_n = 1; d = 1;
        @(posedge clk); #1;
        check(1, "q captures d=1");

        d = 0;
        @(posedge clk); #1;
        check(0, "q captures d=0");

        d = 1;
        @(posedge clk); #1;
        rst_n = 0;
        #1 check(0, "async reset clears q mid-flight");

        if (errors == 0) $display("\n=== ALL TESTS PASSED ===");
        else             $display("\n=== %0d TEST(S) FAILED ===", errors);

        $finish;
    end

endmodule
