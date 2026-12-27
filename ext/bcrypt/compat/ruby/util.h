// The only ruby/util.h facility requested by bcrypt's wrapper.c is a
// fallback for strdup. Linux provides it directly in <string.h>.
#include <string.h>
struct crypt_data;
