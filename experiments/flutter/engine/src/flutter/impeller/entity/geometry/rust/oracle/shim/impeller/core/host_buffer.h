// Not an upstream file: HostBuffer as one growing block of host memory,
// as the Rust port's impeller_tessellator::core::HostBuffer (see
// ../../README): Emplace reserves `length` bytes at the next offset aligned
// to `align`, zero-filled, and copies `buffer` into them when there is one.
#ifndef ORACLE_SHIM_IMPELLER_CORE_HOST_BUFFER_H_
#define ORACLE_SHIM_IMPELLER_CORE_HOST_BUFFER_H_
#include <cstring>
#include <memory>
#include <vector>
#include "impeller/core/buffer_view.h"
namespace impeller {
class HostBuffer {
 public:
  HostBuffer()
      : bytes_(std::make_shared<std::vector<uint8_t>>()),
        device_buffer_(std::make_shared<DeviceBuffer>(bytes_.get())) {}
  BufferView Emplace(const void* buffer, size_t length, size_t align) {
    size_t offset = bytes_->size();
    if (align != 0 && offset % align != 0) {
      offset += align - offset % align;
    }
    bytes_->resize(offset + length, 0);
    if (buffer) {
      std::memcpy(bytes_->data() + offset, buffer, length);
    }
    return BufferView(device_buffer_, Range{offset, length});
  }
  const uint8_t* ViewBytes(const BufferView& view) const {
    return bytes_->data() + view.GetRange().offset;
  }
  void Reset() { bytes_->clear(); }
 private:
  std::shared_ptr<std::vector<uint8_t>> bytes_;
  std::shared_ptr<DeviceBuffer> device_buffer_;
};
}  // namespace impeller
#endif
