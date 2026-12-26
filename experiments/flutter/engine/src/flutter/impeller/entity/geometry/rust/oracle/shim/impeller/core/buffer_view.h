// Not an upstream file: impeller/core/buffer_view.h's interface over the
// host-memory DeviceBuffer (see ../../README).
#ifndef ORACLE_SHIM_IMPELLER_CORE_BUFFER_VIEW_H_
#define ORACLE_SHIM_IMPELLER_CORE_BUFFER_VIEW_H_
#include <memory>
#include "impeller/core/device_buffer.h"
namespace impeller {
class BufferView {
 public:
  BufferView() = default;
  BufferView(std::shared_ptr<DeviceBuffer> buffer, Range range)
      : buffer_(std::move(buffer)), range_(range) {}
  DeviceBuffer* GetBuffer() const { return buffer_.get(); }
  Range GetRange() const { return range_; }
  explicit operator bool() const { return static_cast<bool>(buffer_); }
 private:
  std::shared_ptr<DeviceBuffer> buffer_;
  Range range_;
};
}  // namespace impeller
#endif
