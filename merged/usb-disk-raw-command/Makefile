all: rawcmd_test cdspeed cdread_test
rawcmd_test: rawcmd_test.c
	gcc -o rawcmd_test rawcmd_test.c
cdspeed: cdspeed.c
	gcc -o cdspeed cdspeed.c
cdread_test: cdread_test.c
	gcc -o cdread_test cdread_test.c
clean:
	rm -f rawcmd_test cdspeed cdread_test
