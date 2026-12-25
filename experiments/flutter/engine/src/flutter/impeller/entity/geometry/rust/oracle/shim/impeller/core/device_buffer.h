// Not an upstream file: a host-memory DeviceBuffer (see ../../README).
#ifndef ORACLE_SHIM_IMPELLER_CORE_DEVICE_BUFFER_H_
#define ORACLE_SHIM_IMPELLER_CORE_DEVICE_BUFFER_H_
#include <cstdint>
#include <vector>
#include "impeller/core/formats.h"
namespace impeller {
class DeviceBuffer {
 public:
  explicit DeviceBuffer(std::vector<uint8_t>* bytes) : bytes_(bytes) {}
  uint8_t* OnGetContents() const { return bytes_->data(); }
  void Flush(Range) const {}
 private:
  std::vector<uint8_t>* bytes_;
};
}  // namespace impeller
#endif
