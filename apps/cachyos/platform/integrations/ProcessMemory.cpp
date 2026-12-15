#include "ProcessMemory.h"

#if defined(__GLIBC__)
#include <malloc.h>
#endif

ProcessMemory::ProcessMemory(QObject* parent)
    : QObject(parent)
{
}

bool ProcessMemory::trim()
{
#if defined(__GLIBC__)
    return malloc_trim(0) != 0;
#else
    return false;
#endif
}
