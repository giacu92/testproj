.PHONY: sim clean

sim:
	verilator -f flist.f
	@echo "Verilator compilation complete. C++ files in obj_dir/"
	./obj_dir/Vtop

clean:
	rm -rf obj_dir