CFLAGS += -O2 -Wall -Wextra -Werror -fPIC

clock.so: clock.c
	$(CC) $(CFLAGS) -shared -Wl,-z,defs -o $@.new $< $(shell pkg-config --cflags --libs gtk+-3.0) -lm
	mv $@.new $@
