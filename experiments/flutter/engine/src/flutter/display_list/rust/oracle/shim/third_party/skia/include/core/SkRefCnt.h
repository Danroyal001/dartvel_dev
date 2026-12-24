// Not an upstream file: a stand-in for Skia's SkRefCnt.h for the display_list
// oracle, which builds upstream display_list sources without a Skia checkout.
// It has the same layout as Skia's SkRefCnt (a vtable and a 32-bit atomic
// count) and the sk_sp members the display list uses.
#ifndef DL_ORACLE_SHIM_SKREFCNT_H_
#define DL_ORACLE_SHIM_SKREFCNT_H_
#include <atomic>
#include <cstddef>
#include <utility>
class SkRefCnt {
 public:
  SkRefCnt() : fRefCnt(1) {}
  virtual ~SkRefCnt() = default;
  bool unique() const { return fRefCnt.load(std::memory_order_acquire) == 1; }
  void ref() const { fRefCnt.fetch_add(1, std::memory_order_relaxed); }
  void unref() const {
    if (fRefCnt.fetch_add(-1, std::memory_order_acq_rel) == 1) {
      delete this;
    }
  }
 private:
  mutable std::atomic<int32_t> fRefCnt;
};
template <typename T>
class sk_sp {
 public:
  sk_sp() : fPtr(nullptr) {}
  sk_sp(std::nullptr_t) : fPtr(nullptr) {}
  explicit sk_sp(T* obj) : fPtr(obj) {}
  sk_sp(const sk_sp& that) : fPtr(that.fPtr) { if (fPtr) fPtr->ref(); }
  sk_sp(sk_sp&& that) : fPtr(that.fPtr) { that.fPtr = nullptr; }
  ~sk_sp() { if (fPtr) fPtr->unref(); }
  sk_sp& operator=(sk_sp that) { std::swap(fPtr, that.fPtr); return *this; }
  T* get() const { return fPtr; }
  T* operator->() const { return fPtr; }
  T& operator*() const { return *fPtr; }
  explicit operator bool() const { return fPtr != nullptr; }
 private:
  T* fPtr;
};
template <typename T, typename... Args>
sk_sp<T> sk_make_sp(Args&&... args) {
  return sk_sp<T>(new T(std::forward<Args>(args)...));
}
template <typename T>
sk_sp<T> sk_ref_sp(T* obj) {
  if (obj) obj->ref();
  return sk_sp<T>(obj);
}
#endif
