/* EGL device enumeration is an extension available via eglGetProcAddress.
 * Node's FFI can call named symbols only, so expose this one by name. */
#include <stdint.h>
typedef unsigned (*query_devices)(int32_t, void **, int32_t *);
extern void (*eglGetProcAddress(const char *name))(void);

void *film_device(int32_t index)
{
    void *devices[32];
    int32_t count = 0;
    query_devices query = (query_devices)eglGetProcAddress("eglQueryDevicesEXT");
    if (!query || !query(32, devices, &count) || index < 0 || index >= count)
        return 0;
    return devices[index];
}
