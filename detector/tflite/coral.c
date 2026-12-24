// Finds the Coral's driver when it is needed, so that Beacon also builds and runs without it.
// The driver's functions are described in `tflite/public/edgetpu_c.h` of libedgetpu.
#include <dlfcn.h>
#include <stddef.h>

struct device {
    int type;
    const char *path;
};

typedef struct device *(*list_devices)(size_t *count);
typedef void (*free_devices)(struct device *devices);
typedef void *(*create_delegate)(int type, const char *path, const void *options, size_t option_count);
typedef void (*free_delegate)(void *delegate);

static void *find(const char *name) {
    static void *driver;
    if (!driver) driver = dlopen("libedgetpu.so.1", RTLD_NOW | RTLD_LOCAL);
    return driver ? dlsym(driver, name) : NULL;
}

// How many Corals there are, or -1 without the driver.
int BeaconCoralCount(void) {
    list_devices list = (list_devices)find("edgetpu_list_devices");
    free_devices free_list = (free_devices)find("edgetpu_free_devices");
    if (!list || !free_list) return -1;
    size_t count = 0;
    struct device *devices = list(&count);
    if (devices) free_list(devices);
    return (int)count;
}

// What lets TensorFlow Lite use the first Coral, or NULL.
void *BeaconCoralOpen(void) {
    list_devices list = (list_devices)find("edgetpu_list_devices");
    free_devices free_list = (free_devices)find("edgetpu_free_devices");
    create_delegate create = (create_delegate)find("edgetpu_create_delegate");
    if (!list || !free_list || !create) return NULL;
    size_t count = 0;
    struct device *devices = list(&count);
    void *delegate = count > 0 ? create(devices[0].type, devices[0].path, NULL, 0) : NULL;
    if (devices) free_list(devices);
    return delegate;
}

void BeaconCoralClose(void *delegate) {
    free_delegate free_it = (free_delegate)find("edgetpu_free_delegate");
    if (free_it) free_it(delegate);
}
