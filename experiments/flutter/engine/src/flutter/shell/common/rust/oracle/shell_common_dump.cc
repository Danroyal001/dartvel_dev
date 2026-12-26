// Not an upstream file: real-C++ oracle for the shell/common port. Reads
// commands on stdin and prints what upstream's code does;
// src/bin/shell_common_dump.rs is the same program over the port.
//
//   enc <hex>               Base64::Encode (and EncodedSize)
//   dec <hex>               Base64::Decode of those bytes as a std::string,
//                           with and without a destination
//   pnew <depth>            a new Pipeline<int> (pipeline.h)
//   prod <slot>             Produce() into continuation slot 0..3
//   prodie <slot>           ProduceIfEmpty()
//   comp <slot> <v>         Complete(make_unique<int>(v)), or nullptr if v < 0
//   drop <slot>             destroy the slot's continuation
//   cons                    Consume, printing what the consumer receives
//   consnull                Consume(nullptr)
//   tname <type> <prefix>   ThreadHostConfig::MakeThreadName (prefix "-" = "")
//   tmask <ops...> .        ThreadHostConfig setters, then type_mask
//   rnew <threshold>        ResourceCacheLimitCalculator
//   radd <id> <limit>       an item, its weak pointer added
//   rdel <id>               destroy the item
//   rget                    GetResourceCacheMaxBytes
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "flutter/fml/memory/weak_ptr.h"
#include "flutter/shell/common/base64.h"
#include "flutter/shell/common/pipeline.h"
#include "flutter/shell/common/resource_cache_limit_calculator.h"
#include "flutter/shell/common/thread_host.h"

using namespace flutter;

static std::string unhex(const std::string& hex) {
  std::string out;
  if (hex == "-") return out;
  for (size_t i = 0; i + 1 < hex.size(); i += 2) {
    out.push_back(static_cast<char>(std::stoi(hex.substr(i, 2), nullptr, 16)));
  }
  return out;
}

static void print_hex(const unsigned char* data, size_t length) {
  if (length == 0) std::printf("-");
  for (size_t i = 0; i < length; i++) std::printf("%02x", data[i]);
}

static const char* error_name(Base64::Error error) {
  switch (error) {
    case Base64::Error::kNone: return "none";
    case Base64::Error::kBadPadding: return "badpadding";
    case Base64::Error::kBadChar: return "badchar";
  }
  return "?";
}

class Item : public ResourceCacheLimitItem {
 public:
  explicit Item(size_t limit) : limit_(limit), weak_factory_(this) {}
  size_t GetResourceCacheLimit() override { return limit_; }
  fml::WeakPtr<ResourceCacheLimitItem> GetWeakPtr() {
    return weak_factory_.GetWeakPtr();
  }

 private:
  size_t limit_;
  fml::WeakPtrFactory<Item> weak_factory_;
};

int main() {
  using IntPipeline = Pipeline<int>;
  std::shared_ptr<IntPipeline> pipeline;
  IntPipeline::ProducerContinuation slots[4];
  std::unique_ptr<ResourceCacheLimitCalculator> calculator;
  std::map<int, std::unique_ptr<Item>> items;
  std::string op;
  while (std::cin >> op) {
    if (op == "enc") {
      std::string hex;
      std::cin >> hex;
      std::string input = unhex(hex);
      std::vector<unsigned char> buffer(Base64::EncodedSize(input.size()) + 1);
      size_t length = Base64::Encode(input.data(), input.size(), buffer.data());
      std::printf("enc %zu %zu ", length, Base64::EncodedSize(input.size()));
      std::fwrite(buffer.data(), 1, length, stdout);
      std::printf("\n");
    } else if (op == "dec") {
      std::string hex;
      std::cin >> hex;
      std::string input = unhex(hex);
      size_t measured = 12345;
      auto measure_error = Base64::Decode(input.c_str(), input.length(), nullptr, &measured);
      std::vector<unsigned char> buffer(input.size() + 8);
      size_t length = 12345;
      auto error = Base64::Decode(input.c_str(), input.length(), buffer.data(), &length);
      std::printf("dec %s %zu %s ", error_name(measure_error), measured, error_name(error));
      if (error == Base64::Error::kNone) {
        std::printf("%zu ", length);
        print_hex(buffer.data(), length);
      } else {
        std::printf("%zu", length);
      }
      std::printf("\n");
    } else if (op == "pnew") {
      int depth;
      std::cin >> depth;
      for (auto& slot : slots) slot = IntPipeline::ProducerContinuation();
      pipeline = std::make_shared<IntPipeline>(depth);
      std::printf("pnew valid=%d\n", pipeline->IsValid());
    } else if (op == "prod" || op == "prodie") {
      int slot;
      std::cin >> slot;
      slots[slot] = op == "prod" ? pipeline->Produce() : pipeline->ProduceIfEmpty();
      std::printf("%s %d\n", op.c_str(), static_cast<bool>(slots[slot]));
    } else if (op == "comp") {
      int slot, value;
      std::cin >> slot >> value;
      auto result = slots[slot].Complete(value < 0 ? nullptr : std::make_unique<int>(value));
      std::printf("comp %d %d %d\n", result.success, result.is_first_item, static_cast<bool>(slots[slot]));
    } else if (op == "drop") {
      int slot;
      std::cin >> slot;
      slots[slot] = IntPipeline::ProducerContinuation();
      std::printf("drop\n");
    } else if (op == "cons") {
      std::string received = "not-called";
      auto result = pipeline->Consume([&received](std::unique_ptr<int> value) {
        received = value ? std::to_string(*value) : "null";
      });
      std::printf("cons %d %s\n", static_cast<int>(result), received.c_str());
    } else if (op == "consnull") {
      auto result = pipeline->Consume(nullptr);
      std::printf("consnull %d\n", static_cast<int>(result));
    } else if (op == "tname") {
      int type;
      std::string prefix;
      std::cin >> type >> prefix;
      if (prefix == "-") prefix = "";
      std::printf("tname %s\n", ThreadHost::ThreadHostConfig::MakeThreadName(
                                    static_cast<ThreadHost::Type>(type), prefix)
                                    .c_str());
    } else if (op == "tmask") {
      uint64_t mask;
      std::cin >> mask;
      ThreadHost::ThreadHostConfig config(mask);
      std::string setter;
      while (std::cin >> setter && setter != ".") {
        fml::Thread::ThreadConfig thread_config(setter);
        if (setter == "ui") config.SetUIConfig(thread_config);
        if (setter == "platform") config.SetPlatformConfig(thread_config);
        if (setter == "raster") config.SetRasterConfig(thread_config);
        if (setter == "io") config.SetIOConfig(thread_config);
        if (setter == "profiler") config.SetProfilerConfig(thread_config);
      }
      std::printf("tmask %llu", static_cast<unsigned long long>(config.type_mask));
      for (int type : {1, 2, 4, 8, 16}) {
        std::printf(" %d", config.isThreadNeeded(static_cast<ThreadHost::Type>(type)));
      }
      std::printf("\n");
    } else if (op == "rnew") {
      size_t threshold;
      std::cin >> threshold;
      items.clear();
      calculator = std::make_unique<ResourceCacheLimitCalculator>(threshold);
    } else if (op == "radd") {
      int id;
      size_t limit;
      std::cin >> id >> limit;
      items[id] = std::make_unique<Item>(limit);
      calculator->AddResourceCacheLimitItem(items[id]->GetWeakPtr());
    } else if (op == "rdel") {
      int id;
      std::cin >> id;
      items.erase(id);
    } else if (op == "rget") {
      std::printf("rget %zu\n", calculator->GetResourceCacheMaxBytes());
    } else {
      return 2;
    }
  }
  for (auto& slot : slots) slot = IntPipeline::ProducerContinuation();
}
