#pragma once
#include <QThreadPool>
#include <linux/capability.h>
#include <sys/syscall.h>
#include <unistd.h>

// CI runs as root, which may write to a read-only folder.
inline void obeyPermissions()
{
    __user_cap_header_struct header{_LINUX_CAPABILITY_VERSION_3, 0};
    __user_cap_data_struct data[_LINUX_CAPABILITY_U32S_3]{};
    if (syscall(SYS_capget, &header, data) != 0)
        return;
    data[0].effective &= ~(1U << CAP_DAC_OVERRIDE);
    syscall(SYS_capset, &header, data);
    // Only for this thread and those it starts: end the old workers.
    QThreadPool::globalInstance()->waitForDone();
}
