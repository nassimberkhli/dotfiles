CFLAGS += -O2 -Wall -Wextra -Werror -fPIC
PKGS = gtk+-3.0 gtk-layer-shell-0

mixer.so: mixer.c
	$(CC) $(CFLAGS) -shared -Wl,-z,defs -o $@.new $< $(shell pkg-config --cflags --libs $(PKGS))
	mv $@.new $@
