# 软件光栅化渲染器

**C++17 / 纯 CPU / 不依赖任何图形 API**

![五种着色模式](images/shading_compare.png)

---

## 这是什么

一个从零实现的**软件光栅化渲染器**。不调用 OpenGL、DirectX 或 Vulkan——所有三角形都在 CPU 上逐像素光栅化，结果写进一块内存，最后用 OpenCV 存成 PNG。

| 指标 | 数值 |
|---|---|
| 分辨率 | 700 × 700 |
| 测试模型 | Spot（3225 顶点 / 5856 三角形） |
| 单帧耗时 | 10–34 ms（无 AA，视着色模式而定，Release） |
| 代码量 | 约 1200 行 C++（不含第三方 OBJ 解析库） |
| 外部依赖 | Eigen + OpenCV（仅用于数学运算与图像读写） |

---

## 效果

| 模式 | 说明 |
|---|---|
| **Phong** | 纯色 + Blinn-Phong 光照，双光源，带距离衰减 |
| **Texture** | 纹理映射 + 光照 |
| **Normal** | 视空间法线可视化（调试用） |
| **Bump** | 用高度图扰动法线，几何不变 |
| **Displacement** | 用高度图扰动法线**并**移动顶点 |

<p align="center">
  <img src="images/hero.png" width="420">
</p>

### 抗锯齿：4× MSAA

![MSAA 对比](images/msaa_compare.png)

每像素 4 个子采样点，**各自独立做深度测试**；一个片元无论覆盖几个采样点，**只着色一次**；全部画完后 resolve 取平均。

相比无 AA 只增加约 **1.7×** 用时——因为着色没有重复计算。

---

## 技术特性

- **变换管线**：MVP 矩阵、视口变换、透视除法
- **光栅化**：包围盒裁剪、叉积内外判定
- **插值**：重心坐标插值任意顶点属性
- **深度**：透视校正的深度插值 + Z-Buffer
- **抗锯齿**：4× MSAA（逐采样点深度、单次着色、resolve 平均）
- **光照**：Blinn-Phong（环境光 / 漫反射 / 高光），双光源 + 平方反比衰减
- **纹理**：UV 采样、边界钳位
- **法线贴图**：TBN 坐标系构建、高度图求偏导、切线空间法线扰动
- **位移贴图**：沿法线方向移动顶点位置

---

## 我实现的部分

项目基于 GAMES101 的作业框架。为清楚起见，明确区分：

| 模块 | 来源 |
|---|---|
| 投影矩阵 `get_projection_matrix` | ✅ 我写的 |
| 光栅化主体（包围盒、遍历、深度测试） | ✅ 我写的 |
| 透视校正深度插值 | ✅ 我写的 |
| Blinn-Phong 着色器 | ✅ 我写的 |
| 纹理着色器 | ✅ 我写的 |
| Bump / Displacement 着色器（含 TBN） | ✅ 我写的 |
| 纹理边界钳位（修复越界崩溃） | ✅ 我写的 |
| 4× MSAA 抗锯齿（逐采样点深度 + resolve） | ✅ 我写的 |
| `Triangle` / `Texture` 数据结构 | 框架提供 |
| OBJ 解析（`OBJ_Loader.h`） | 框架提供 |
| 命令行与显示框架 | 框架提供 |

---

## 实现要点

### 1. 光栅化：从三角形到像素

对每个三角形先求屏幕空间的**包围盒**，再逐像素判断中心是否在三角形内：

```cpp
int minX = std::max(0, (int)std::floor(std::min({v[0].x(), v[1].x(), v[2].x()})));
int maxX = std::min(width - 1, (int)std::ceil(std::max({v[0].x(), v[1].x(), v[2].x()})));
// y 同理
```

内外判定用**二维叉积**：三条边的叉积同号即在内部。

以一个 485×243 的三角形为例，包围盒把遍历量从全屏 490,000 像素降到约 118,000，减少约 76% 的无效判定。

### 2. 透视校正插值

顶点经过投影后，`w` 携带了深度信息（框架刻意只除 x/y/z，保留 `w`）。屏幕空间的线性插值会产生透视失真，正确做法是：

```
Z  = 1 / (α/w₀ + β/w₁ + γ/w₂)
z' = (α·z₀/w₀ + β·z₁/w₁ + γ·z₂/w₂) · Z
```

其中 `α, β, γ` 是重心坐标。

### 3. Blinn-Phong 光照

```
ambient  = ka ⊙ Ia
diffuse  = kd ⊙ (I/r²) · max(0, N·L)
specular = ks ⊙ (I/r²) · (N·H)^p        H = normalize(L + V)
```

- `max(0, ·)` 不可省：背面的光源贡献必须为 0，而不是负值
- 两个光源分别在 `(20,20,20)` 和 `(-20,20,0)`，强度 500
- 高光指数 `p = 150`

### 4. TBN 与法线扰动

法线贴图存的是**切线空间**的法线，需要构建表面局部坐标系：

```
n = 法线
t = (n.x·n.y/√(n.x²+n.z²), √(n.x²+n.z²), n.z·n.y/√(n.x²+n.z²))
b = n × t
TBN = [t  b  n]

dU = kh·kn·(h(u+1/w, v) − h(u, v))
dV = kh·kn·(h(u, v+1/h) − h(u, v))
ln = normalize(−dU, −dV, 1)
n' = normalize(TBN · ln)
```

`dU/dV` 是高度图的偏导数——坡度越陡，法线偏得越多。

### 5. Bump vs Displacement

| | 法线 | 顶点位置 | 轮廓 |
|---|---|---|---|
| Bump | 扰动 | 不变 | 光滑 |
| Displacement | 扰动 | `p += kn·n·h` | 凹凸 |

对比图里能直接看出：Bump 的牛轮廓依然光滑，Displacement 的轮廓明显毛糙。

---

## 性能

700×700，5856 三角形，Release 构建，3 次取平均：

| 模式 | 无 AA | 4× MSAA |
|---|---|---|
| Phong | 22.7 ms | 38.3 ms |
| Texture | 25.1 ms | 43.7 ms |
| Normal | 10.1 ms | 21.4 ms |
| Bump | 17.0 ms | 30.8 ms |
| Displacement | 33.7 ms | 51.0 ms |

> 只统计 `r.draw()`（程序内置 `std::chrono` 计时），不含进程启动与 PNG 编码。
> 700 × 700，5856 三角形，Release 构建，3 次平均。

---

## 构建

**依赖**

| 组件 | 版本 |
|---|---|
| 编译器 | g++ 16.2 (MinGW-w64 UCRT64) |
| CMake | ≥ 3.10 |
| OpenCV | 5.0 |
| Eigen | 3.4 |

**Windows（MSYS2）**

```powershell
pacman -S mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-cmake mingw-w64-ucrt-x86_64-opencv mingw-w64-ucrt-x86_64-eigen3
.\build.ps1
```

**手动构建**

```bash
cmake -S . -B build -G Ninja -DCMAKE_PREFIX_PATH=/path/to/opencv -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

---

## 运行

```bash
cd build
./SoftRenderer output.png            # 默认 phong
./SoftRenderer output.png texture    # 纹理
./SoftRenderer output.png normal     # 法线可视化
./SoftRenderer output.png bump       # 法线扰动
./SoftRenderer output.png displacement
```

> 必须在 `build/` 目录下运行——模型路径是相对路径 `../models/spot/`。

---

## 目录结构

```
SoftRenderer/
├── main.cpp              # 入口、5 个片元着色器、投影矩阵
├── rasterizer.cpp/.hpp   # 光栅化器：变换、遍历、深度测试
├── Triangle.cpp/.hpp     # 三角形数据结构
├── Shader.hpp            # 片元着色器的输入数据包
├── Texture.hpp           # 纹理采样
├── OBJ_Loader.h          # OBJ 解析（第三方）
├── models/spot/          # 模型与贴图
├── images/               # 效果图
├── docs/                 # 技术说明
└── build.ps1             # 构建脚本
```

---

## 已知限制

- 无背面剔除，无视锥体裁剪
- 插值使用屏幕空间线性（深度除外），掠射角下有轻微纹理拉伸
- 只支持三角形图元，无纹理过滤（最近邻采样）

## 参考

- GAMES101《现代计算机图形学入门》（闫令琪）
- 《Real-Time Rendering》第 4 版
