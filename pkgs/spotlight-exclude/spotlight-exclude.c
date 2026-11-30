// Adds paths to the Spotlight Search Privacy list, as System Settings does.
// macOS has no public API or command for this list. The Spotlight settings
// pane calls these private CoreServices functions, so this tool calls them too.
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <sys/stat.h>

#define CORE_SERVICES \
  "/System/Library/Frameworks/CoreServices.framework/CoreServices"

typedef CFArrayRef (*CopyExclusionListFn)(void);
// Returns 0 on success. A missing path returns -71.
typedef int (*SetExclusionFn)(CFStringRef path, Boolean exclude);

int main(int argc, char **argv) {
  if (argc < 2) {
    fprintf(stderr, "usage: spotlight-exclude PATH...\n");
    return 2;
  }

  void *handle = dlopen(CORE_SERVICES, RTLD_LAZY);
  CopyExclusionListFn copyExclusionList =
      handle ? (CopyExclusionListFn)dlsym(handle, "_MDCopyExclusionList")
             : NULL;
  SetExclusionFn setExclusion =
      handle ? (SetExclusionFn)dlsym(handle, "_MDSetExclusion") : NULL;
  if (copyExclusionList == NULL || setExclusion == NULL) {
    fprintf(stderr,
            "spotlight-exclude: CoreServices has no Spotlight exclusion "
            "functions\n");
    return 1;
  }

  CFArrayRef current = copyExclusionList();
  int status = 0;
  for (int i = 1; i < argc; i++) {
    struct stat info;
    // A path can exist on only some hosts, for example ~/Work.
    if (stat(argv[i], &info) != 0) {
      printf("spotlight-exclude: skipped missing %s\n", argv[i]);
      continue;
    }

    CFStringRef path =
        CFStringCreateWithFileSystemRepresentation(NULL, argv[i]);
    if (current != NULL &&
        CFArrayContainsValue(current,
                             CFRangeMake(0, CFArrayGetCount(current)), path)) {
      CFRelease(path);
      continue;
    }

    int result = setExclusion(path, true);
    if (result == 0) {
      printf("spotlight-exclude: added %s\n", argv[i]);
    } else {
      fprintf(stderr, "spotlight-exclude: could not add %s (error %d)\n",
              argv[i], result);
      status = 1;
    }
    CFRelease(path);
  }

  if (current != NULL) {
    CFRelease(current);
  }
  return status;
}
